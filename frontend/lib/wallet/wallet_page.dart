// KO: 결제수단과 예정 수입을 조회해 목록을 조립하고, 추가·수정 화면을 열며 저장이나 삭제 후 탭 갱신을 연결한다. | EN: Loads payment methods and planned income, assembles the Wallet lists, opens add and edit screens, and refreshes tabs after saves or deletions.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../calendar/calendar_access.dart';
import '../data/payment_methods/payment_method_repository.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/income_models.dart';
import '../models/payment_method.dart';
import '../navigation/guest_save_prompt.dart';
import '../navigation/income_changes.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_shell.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/wallet_changes.dart';
import 'income_form_page.dart';
import 'wallet_card_form_page.dart';
import 'widgets/wallet_credit_limit_sheet.dart';
import 'widgets/wallet_income_section.dart';
import 'widgets/wallet_payment_methods_section.dart';

/// 사용자 지갑의 결제수단을 표시한다.
class WalletPage extends StatefulWidget {
  const WalletPage({super.key, required this.isMember});
  final bool isMember;

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  List<PaymentMethod>? _methods;
  bool _failed = false;
  bool _changed = false;
  String? _incomeLedgerId;
  List<IncomePlan>? _incomePlans;
  bool _incomeFailed = false;

  /// 서버가 반환한 활성 결제수단 중 신용카드만 한도에 포함한다.
  int get _creditCardCount => _methods?.where((method) => method.type == 'credit').length ?? 0;

  /// 각 그룹의 추가 순서는 유지하고 기본 Cash는 마지막에 표시한다.
  List<PaymentMethod> get _orderedMethods => [
    ..._methods!.where((method) => method.type == 'credit'),
    ..._methods!.where((method) => method.type == 'cash-like' && !method.isBuiltInCash),
    ..._methods!.where((method) => method.isBuiltInCash),
  ];

  @override
  void initState() {
    super.initState();
    walletRevision.addListener(_walletDidChange);
    incomeRevision.addListener(_incomeDidChange);
    _load();
    if (widget.isMember) unawaited(_loadIncome());
  }

  /// 다른 탭에서 변경된 결제수단을 다시 조회한다.
  void _walletDidChange() { if (widget.isMember && mounted) unawaited(_load()); }

  /// 입금 확정 후 유지 중인 지갑에서도 다음 예정 회차를 다시 불러온다.
  void _incomeDidChange() { if (widget.isMember && mounted) unawaited(_loadIncome()); }

  /// 지갑 결제수단과 별도로 활성 예정 수입을 조회한다.
  Future<void> _loadIncome() async {
    final access = CalendarAccess.instance;
    if (access == null) {
      setState(() => _incomeFailed = true);
      return;
    }
    setState(() => _incomeFailed = false);
    try {
      final ledger = _incomeLedgerId ?? await access.loadLedgerId();
      final plans = await access.loadIncomePlans(ledger);
      if (mounted) setState(() { _incomeLedgerId = ledger; _incomePlans = plans; });
    } catch (_) {
      if (mounted) setState(() => _incomeFailed = true);
    }
  }

  @override
  void dispose() {
    walletRevision.removeListener(_walletDidChange);
    incomeRevision.removeListener(_incomeDidChange);
    super.dispose();
  }

  /// 기존 지갑을 유지하면서 루트 내비게이터에 수입 추가 또는 급여 편집을 연다.
  Future<void> _openIncomeForm({IncomePlan? paycheck}) async {
    if (!widget.isMember) {
      await showGuestSavePrompt(context);
      return;
    }
    final access = CalendarAccess.instance;
    final methods = _orderedMethods;
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(
      builder: (_) => paycheck == null
          ? IncomeFormPage(
              methods: methods,
              onSave: (input) async {
                if (access == null) throw StateError('Income API is not configured');
                final ledger = _incomeLedgerId ?? await access.loadLedgerId();
                await access.createIncomeRecord(ledger, input);
              },
            )
          : IncomeFormPage.editPaycheck(
              plan: paycheck,
              onUpdatePlan: (input) async {
                if (access == null) throw StateError('Income API is not configured');
                final ledger = _incomeLedgerId ?? await access.loadLedgerId();
                await access.updatePaycheckPlan(ledger, paycheck.id, input);
              },
              onDeletePlan: () async {
                if (access == null) throw StateError('Income API is not configured');
                final ledger = _incomeLedgerId ?? await access.loadLedgerId();
                await access.deleteIncomePlan(ledger, paycheck.id);
              },
            ),
    ));
    if (saved == true && mounted) notifyIncomeChanged();
  }

  /// 회원 결제수단을 서버에서 불러오고 게스트는 빈 목록으로 시작한다.
  Future<void> _load() async {
    if (!widget.isMember) {
      setState(() => _methods = const []);
      return;
    }
    setState(() {
      _failed = false;
      _methods = null;
    });
    try {
      final methods = await PaymentMethodRepository.instance
          .listPaymentMethods();
      if (mounted) setState(() => _methods = methods);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// 카드 입력을 시작하기 전에 Free 한도를 안내한다.
  Future<void> _addCard() async {
    if (_creditCardCount < freeCreditCardLimit) {
      await _edit();
      return;
    }

    final seePro = await showWalletCreditLimitSheet(
      context,
      onAddDebit: () => _edit(fromCreditLimitSheet: true),
    );
    if (mounted && seePro == true) showComingSoonToast(context);
  }

  /// 저장 후 목록과 홈 달력을 갱신할 수 있게 변경 여부를 보관한다.
  Future<void> _edit({PaymentMethod? method, bool fromCreditLimitSheet = false}) async {
    if (!widget.isMember) {
      await showGuestSavePrompt(context);
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = MaterialPageRoute<bool>(
      builder: (_) => WalletCardFormPage(method: method, cashLikeOnly: fromCreditLimitSheet),
    );
    // Debit 폼의 진입 전환이 끝난 뒤 아래의 한도 시트를 제거한다.
    final changed = await (fromCreditLimitSheet
        ? navigator.pushReplacement<bool, bool>(route)
        : navigator.push(route));
    if (!mounted || changed != true) return;
    _changed = true;
    notifyWalletChanged();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: MainTabScope.maybeOf(context) != null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) context.pop(_changed);
    },
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppTokens.surface,
        body: SafeArea(
          bottom: false,
          child: _failed
              ? Center(
                  child: AppButton(label: 'Try again', onPressed: _load),
                )
              : _methods == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowSpacing: AppSpacing.sm,
                      children: [
                        Text('Wallet', style: AppTypography.heading2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: AppChip(
                            label: 'Free · $_creditCardCount / $freeCreditCardLimit credit cards',
                            tone: AppChipTone.status,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    WalletPaymentMethodsSection(
                      methods: _orderedMethods,
                      onAdd: _addCard,
                      onEdit: (method) => _edit(method: method),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    WalletIncomeSection(
                      isMember: widget.isMember,
                      plans: _incomePlans,
                      hasError: _incomeFailed,
                      onRetry: _loadIncome,
                      onAdd: _openIncomeForm,
                      onEdit: (plan) => _openIncomeForm(paycheck: plan),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: MainTabNavigation(
          selectedIndex: 3,
          isMember: widget.isMember,
          onSelected: (index) {
            final shell = MainTabScope.maybeOf(context);
            if (shell != null) { shell.select(index); return; }
            if (index == 0) context.pop(_changed);
            if (index == 1 || index == 4) {
              context.pop(MainTabSwitch(index, walletChanged: _changed));
            }
          },
        ),
      ),
    ),
  );
}
