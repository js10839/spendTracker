// KO: 공통 추가 시트에서 스캔·수동 지출·수입 화면을 열고 회원 확인과 저장 후 갱신을 연결한다. | EN: Routes scan, manual expense, and income actions from the shared add sheet and coordinates member access and refresh after saving.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../calendar/calendar_access.dart';
import '../models/calendar_models.dart';
import '../data/receipts/receipt_repository.dart';
import '../data/transactions/transaction_repository.dart';
import '../data/users/user_repository.dart';
import '../design_system/components.dart';
import '../models/manual_transaction.dart';
import '../models/payment_method.dart';
import '../models/user_models.dart';
import '../navigation/expense_changes.dart';
import '../navigation/income_changes.dart';
import '../wallet/income_form_page.dart';
import '../navigation/guest_save_prompt.dart';
import 'manual_entry_page.dart';
import 'receipt_scan_page.dart';
import 'widgets/home_add_sheet.dart';
import 'widgets/receipt_first_scan_sheet.dart';

/// 홈에서 준비된 입력 데이터를 추가 흐름에서 재사용한다.
typedef TransactionEntryData = ({
  String ledgerId,
  List<CalendarPaymentMethod> methods,
  Map<String, String> categories,
});

/// 누른 탭 위에서 추가 시트와 입력 화면을 열고 저장 결과를 공유한다.
Future<void> showTransactionAddFlow(
  BuildContext context, {
  required bool isMember,
  TransactionEntryData? entryData,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final date = DateTime.now();
  final navigator = Navigator.of(context, rootNavigator: true);
  final quota = isMember ? _loadScanQuota() : null;
  var action = await HomeAddSheet.show(
    context,
    date: date,
    quota: quota,
  );
  if (!context.mounted || action == null) return;
  if (!isMember) {
    await showGuestSavePrompt(context);
    return;
  }

  final access = CalendarAccess.instance;
  try {
    if (action == HomeAddAction.scanReceipt) {
      final userId = AuthService.instance.currentUserId;
      final preferences = await SharedPreferences.getInstance();
      final noticeKey = 'receipt_first_scan_seen_$userId';
      // 초기화용 임시 코드
      // await preferences.remove(noticeKey);
      if (!context.mounted || !TickerMode.valuesOf(context).enabled) return;
      if (userId == null || preferences.getBool(noticeKey) != true) {
        final choice = await ReceiptFirstScanSheet.show(context, quota: quota);
        if (!context.mounted || choice == null || AuthService.instance.currentUserId != userId) return;
        if (choice == ReceiptFirstScanAction.enterManually) {
          action = HomeAddAction.enterManually;
        } else if (userId != null) {
          await preferences.setBool(noticeKey, true);
        }
      }
    }

    if (access == null) throw StateError('Calendar API is not configured');
    final needsCategories = action != HomeAddAction.addIncome;
    final ledger = entryData?.ledgerId ?? await access.loadLedgerId();
    final methods = entryData?.methods ?? (await access.loadMonth(ledger, date)).paymentMethods;
    final categories = needsCategories ? entryData?.categories ?? await access.loadCategoryNames() : const <String, String>{};
    // 조회 중 다른 탭으로 이동했다면 이전 탭의 입력 화면을 띄우지 않는다.
    if (!context.mounted || !TickerMode.valuesOf(context).enabled) return;

    /// 직접 입력과 영수증 검토에서 같은 지출 저장 API를 사용한다.
    Future<void> saveExpense(ManualTransaction transaction) async {
      await TransactionRepository(access.ledgers.api)
          .createManual(ledger, transaction);
    }

    final page = switch (action) {
      HomeAddAction.scanReceipt => ReceiptScanPage(
        repository: ReceiptRepository.instance ?? ReceiptRepository(access.ledgers.api),
        date: date,
        methods: methods,
        categories: categories,
        onSave: saveExpense,
        quota: quota,
      ),
      HomeAddAction.enterManually => ManualEntryPage(
        date: date,
        methods: methods,
        categories: categories,
        onSave: saveExpense,
      ),
      HomeAddAction.addIncome => IncomeFormPage(
        methods: [
          for (final method in methods)
            PaymentMethod(
              id: method.id,
              name: method.name,
              type: method.type,
              color: method.color,
              closingDay: method.closingDay,
            ),
        ],
        onSave: (input) => access.createIncomeRecord(ledger, input),
      ),
    };
    final saved = await navigator.push<Object?>(
      MaterialPageRoute(builder: (_) => page),
    );
    if (!context.mounted || saved == null) return;
    if (action == HomeAddAction.addIncome) {
      if (saved == true) notifyIncomeChanged();
    } else {
      notifyExpenseChanged();
    }
  } catch (_) {
    if (context.mounted && TickerMode.valuesOf(context).enabled) {
      showAppToast(context, message: 'Unable to open entry. Please try again.');
    }
  }
}

/// 서버 잔여량을 읽고 실패 시 사용량 표시만 생략한다.
Future<ReceiptQuota?> _loadScanQuota() async {
  final repository = UserRepository.instance;
  if (repository is! ReceiptQuotaRepository) return null;
  try {
    return await (repository as ReceiptQuotaRepository).getReceiptQuota();
  } catch (_) {
    return null;
  }
}
