import 'package:flutter/material.dart';

import '../calendar/calendar_access.dart';
import '../calendar/calendar_models.dart';
import '../data/receipts/receipt_repository.dart';
import '../data/transactions/transaction_repository.dart';
import '../design_system/components.dart';
import '../models/manual_transaction.dart';
import '../models/payment_method.dart';
import '../navigation/expense_changes.dart';
import '../navigation/income_changes.dart';
import '../wallet/income_form_page.dart';
import 'home_preview_data.dart';
import 'manual_entry_page.dart';
import 'receipt_scan_page.dart';
import 'widgets/category_sheet.dart';
import 'widgets/home_add_sheet.dart';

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
  final action = await HomeAddSheet.show(
    context,
    date: date,
    scansUsed: HomePreviewData.scansUsed,
    scanLimit: HomePreviewData.scanLimit,
  );
  if (!context.mounted || action == null) return;

  final access = CalendarAccess.instance;
  final needsCategories = action != HomeAddAction.addIncome;
  final receiptRepository =
      ReceiptRepository.instance ??
      (access == null ? null : ReceiptRepository(access.ledgers.api));
  if (action == HomeAddAction.scanReceipt && receiptRepository == null) {
    showAppToast(context, message: 'Receipt scanning is not configured.');
    return;
  }

  try {
    if (isMember && access == null) {
      throw StateError('Calendar API is not configured');
    }
    final ledger = isMember
        ? entryData?.ledgerId ?? await access!.loadLedgerId()
        : null;
    final methods = ledger == null
        ? null
        : entryData?.methods ??
              (await access!.loadMonth(ledger, date)).paymentMethods;
    final categories = ledger == null || !needsCategories
        ? null
        : entryData?.categories ?? await access!.loadCategoryNames();
    // 조회 중 다른 탭으로 이동했다면 이전 탭의 입력 화면을 띄우지 않는다.
    if (!context.mounted || !TickerMode.valuesOf(context).enabled) return;

    /// 직접 입력과 영수증 검토에서 같은 지출 저장 API를 사용한다.
    Future<void> saveExpense(ManualTransaction transaction) async {
      if (access == null || ledger == null) {
        throw StateError('Sign in to save spending');
      }
      await TransactionRepository(access.ledgers.api)
          .createManual(ledger, transaction);
    }

    final page = switch (action) {
      HomeAddAction.scanReceipt => ReceiptScanPage(
        repository: receiptRepository!,
        date: date,
        methods: methods ?? const [],
        categories:
            categories ??
            {
              for (final category in ItemCategory.values)
                category.name: category.label,
            },
        onSave: saveExpense,
      ),
      HomeAddAction.enterManually => ManualEntryPage(
        date: date,
        methods: methods,
        categories: categories,
        onSave: saveExpense,
      ),
      HomeAddAction.addIncome => IncomeFormPage(
        methods: [
          for (final method in methods ?? HomePreviewData.paymentMethods)
            PaymentMethod(
              id: method.id,
              name: method.name,
              type: method.type,
              color: method.color,
              closingDay: method.closingDay,
            ),
        ],
        loadCalendar: ledger == null
            ? null
            : (month) => access!.loadMonth(ledger, month),
        onSave: ledger == null
            ? null
            : (input) => access!.createIncomeRecord(ledger, input),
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
