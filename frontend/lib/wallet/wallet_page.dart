import 'package:flutter/material.dart';
import 'dart:async';
import '../calendar/calendar_access.dart';
import '../calendar/calendar_dates.dart';
import '../navigation/income_changes.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/main_tab_shell.dart';
import '../navigation/wallet_changes.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../data/payment_methods/payment_method_repository.dart';
import '../design_system/color_picker.dart';
import '../design_system/closing_day_picker.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/income_models.dart';
import '../models/payment_method.dart';
import '../notifications/card_reminders.dart';
import 'income_form_page.dart';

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

  /// 각 그룹의 추가 순서는 유지하고 기본 Cash는 마지막에 표시한다.
  List<PaymentMethod> get _orderedMethods => [
    ..._methods!.where((method) => method.type == 'credit'),
    ..._methods!.where((method) => method.type == 'cash-like' && method.name.trim().toLowerCase() != 'cash'),
    ..._methods!.where((method) => method.type == 'cash-like' && method.name.trim().toLowerCase() == 'cash'),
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
    final access = CalendarAccess.instance;
    final methods = _orderedMethods;
    final loadCalendar = !widget.isMember || access == null ? null : (DateTime month) async {
      final ledger = _incomeLedgerId ?? await access.loadLedgerId();
      return access.loadMonth(ledger, month);
    };
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(
      builder: (_) => paycheck == null
          ? IncomeFormPage(
              methods: methods,
              loadCalendar: loadCalendar,
              onSave: !widget.isMember ? null : (input) async {
                if (access == null) throw StateError('Income API is not configured');
                final ledger = _incomeLedgerId ?? await access.loadLedgerId();
                await access.createIncomeRecord(ledger, input);
              },
            )
          : IncomeFormPage.editPaycheck(
              plan: paycheck,
              loadCalendar: loadCalendar,
              onUpdatePlan: !widget.isMember ? null : (input) async {
                if (access == null) throw StateError('Income API is not configured');
                final ledger = _incomeLedgerId ?? await access.loadLedgerId();
                await access.updatePaycheckPlan(ledger, paycheck.id, input);
              },
            ),
    ));
    if (saved == true && mounted) notifyIncomeChanged();
  }

  /// 지갑과 수입에 같은 추가 행을 쓰고 강조 색상만 구분한다.
  Widget _addRow(String label, Color color, VoidCallback onTap) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return Material(
      color: AppTokens.background,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
          child: Row(spacing: AppSpacing.md, children: [
            _swatch(AppTokens.surface, '+', color),
            Expanded(child: Text(label, style: AppTypography.bodyLargeStrong.copyWith(color: color))),
          ]),
        ),
      ),
    );
  }

  /// 두 종류의 지갑 행에 같은 크기의 아이콘 슬롯을 둔다.
  Widget _swatch(Color background, String glyph, Color foreground, {TextStyle? glyphStyle}) => Container(
    width: 44,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(7)),
    child: Text(glyph, style: (glyphStyle ?? AppTypography.heading3).copyWith(color: foreground)),
  );

  /// 다음 예정 입금일과 금액을 표시한다.
  Widget _incomeRow(IncomePlan plan) {
    final date = plan.displayDate;
    final frequency = switch (plan.frequency) { 'weekly' => 'Weekly', 'biweekly' => 'Biweekly', 'monthly' => 'Monthly', _ => null };
    final title = switch (plan.type) { 'paycheck' => 'Paycheck', 'cashback' => 'Cashback', _ => 'Other' };
    final wholeDollars = MaterialLocalizations.of(context).formatDecimal(plan.amountCents ~/ 100);
    final cents = plan.amountCents % 100;
    final formatted = '+\$$wholeDollars${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
    final weekday = MaterialLocalizations.of(context).formatMediumDate(date).split(',').first;
    final subtitle = [?frequency, '$weekday ${date.month}/${date.day}'].join(' · ');
    return InkWell(
      onTap: plan.type == 'paycheck' ? () => _openIncomeForm(paycheck: plan) : () => showComingSoonToast(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Row(spacing: AppSpacing.lg, children: [
          _swatch(AppTokens.brandLime, '\$', AppTokens.textPrimary, glyphStyle: AppTypography.bodyMediumStrong),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            Text(title, style: AppTypography.bodyLargeStrong),
            Text(subtitle, style: AppTypography.bodyMedium.copyWith(color: AppTokens.textSecondary)),
          ])),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                Flexible(child: Text(formatted, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.bodyLargeStrong)),
                const SizedBox(
                  width: 11,
                  height: 25,
                  child: Center(child: Icon(Icons.chevron_right, size: 16, color: AppTokens.borderStrong)),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  /// 회원은 서버에서 조회하고 게스트는 임시 예시 목록을 사용한다.
  Future<void> _load() async {
    if (!widget.isMember) {
      setState(
        () => _methods = [
          const PaymentMethod(
            id: 'chase',
            name: 'Chase Sapphire',
            type: 'credit',
            closingDay: 5,
            color: '#5A8BFC',
          ),
          const PaymentMethod(
            id: 'amex',
            name: 'Amex Gold',
            type: 'credit',
            closingDay: 15,
            color: '#5AD4FC',
          ),
          const PaymentMethod(
            id: 'debit',
            name: 'BofA Debit',
            type: 'cash-like',
            color: '#FC5B9C',
          ),
          const PaymentMethod(
            id: 'cash',
            name: 'Cash',
            type: 'cash-like',
            color: '#FCA05A',
          ),
        ],
      );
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

  /// 저장 후 목록과 홈 달력을 갱신할 수 있게 변경 여부를 보관한다.
  Future<void> _edit([PaymentMethod? method]) async {
    final result = await Navigator.of(context, rootNavigator: true).push<PaymentMethod>(
      MaterialPageRoute(
        builder: (_) => _WalletForm(method: method, isMember: widget.isMember),
      ),
    );
    if (!mounted || result == null) return;
    if (widget.isMember) {
      _changed = true;
      notifyWalletChanged();
    } else {
      setState(() {
        final index = _methods!.indexWhere((item) => item.id == result.id);
        if (index < 0) {
          _methods!.add(result);
        } else {
          _methods![index] = result;
        }
      });
    }
  }

  /// 날짜의 영문 서수를 표시한다.
  String _ordinal(int day) =>
      '$day${day % 100 >= 11 && day % 100 <= 13 ? 'th' : switch (day % 10) {
              1 => 'st',
              2 => 'nd',
              3 => 'rd',
              _ => 'th',
            }}';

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
                            label: 'Free · ${_methods!.where((item) => item.type == 'credit').length} / 2 credit cards',
                            tone: AppChipTone.status,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.background,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                            for (final method in _orderedMethods)
                            InkWell(
                              onTap:
                                  method.name.toLowerCase() == 'cash' &&
                                      method.type == 'cash-like'
                                  ? null
                                  : () => _edit(method),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: _color(method.color),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            method.name,
                                            style:
                                                AppTypography.bodyLargeStrong,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            method.type == 'credit'
                                                ? 'Credit card · Closes on the ${_ordinal(method.closingDay!)}'
                                                : method.name.toLowerCase() ==
                                                      'cash'
                                                ? 'Built in · Always available'
                                                : 'Debit card · No statement cycle',
                                            style: AppTypography.bodyMedium
                                                .copyWith(
                                                  color:
                                                      AppTokens.textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!(method.name.toLowerCase() == 'cash' &&
                                        method.type == 'cash-like'))
                                      const Icon(
                                        Icons.chevron_right,
                                        color: AppTokens.borderStrong,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _addRow('Add to wallet', AppTokens.brandPurple, _edit),
                    const SizedBox(height: 14),
                    Text(
                      'We never ask for card numbers.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text('Income', style: AppTypography.bodyMediumStrong),
                    const SizedBox(height: AppSpacing.md),
                    if (_incomeFailed) ...[
                      Text('Unable to load upcoming income.', style: AppTypography.bodyMedium.copyWith(color: AppTokens.textSecondary)),
                      TextButton(onPressed: _loadIncome, child: const Text('Try again')),
                    ],
                    if (!widget.isMember || (_incomePlans?.isNotEmpty ?? false)) ...[
                      Material(
                        color: AppTokens.background,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: 6),
                          child: Column(children: [
                            for (final plan in widget.isMember ? _incomePlans! : [_guestIncome]) _incomeRow(plan),
                          ]),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    _addRow('Add income', AppTokens.textPrimary, _openIncomeForm),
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

final _guestIncome = IncomePlan(id: 'sample-paycheck', type: 'paycheck', amountCents: 240000, frequency: 'biweekly', expectedDate: DateTime(2026, 8, 28), displayDate: DateTime(2026, 8, 28), fromName: 'Acme Inc.');

/// 서버의 RGB 문자열을 표시 색상으로 변환한다.
Color _color(String value) =>
    Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);

/// 카드 추가와 기존 카드 수정을 같은 입력 화면에서 처리한다.
class _WalletForm extends StatefulWidget {
  const _WalletForm({this.method, required this.isMember});
  final PaymentMethod? method;
  final bool isMember;
  @override
  State<_WalletForm> createState() => _WalletFormState();
}

class _WalletFormState extends State<_WalletForm> {
  late final TextEditingController _name;
  late bool _credit;
  int? _day;
  late Color _selectedColor;
  CalendarWindow? _currentCycle;
  bool _cycleFailed = false;
  bool _saving = false;
  bool _failed = false;

  /// 서버의 현재 사이클은 저장된 회원 신용카드에만 조회한다.
  bool get _hasSavedCycle => widget.isMember && widget.method?.type == 'credit';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.method?.name ?? '');
    _credit = widget.method?.type != 'cash-like';
    _day = widget.method?.closingDay;
    _selectedColor = widget.method == null
        ? AppPalette.accentRed
        : _color(widget.method!.color);
    if (_hasSavedCycle) unawaited(_loadCurrentCycle());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// 편집 중인 날짜와 별도로 서버에 저장된 카드의 현재 사이클을 조회한다.
  Future<void> _loadCurrentCycle() async {
    setState(() => _cycleFailed = false);
    try {
      final access = CalendarAccess.instance;
      if (access == null) throw StateError('Calendar access is unavailable');
      final cycle = await access.loadCurrentCardCycle(widget.method!.id);
      if (mounted) setState(() => _currentCycle = cycle);
    } catch (_) {
      if (mounted) setState(() => _cycleFailed = true);
    }
  }

  /// 서버의 시작일과 마지막 날을 앱의 날짜 형식으로 표시한다.
  String _formatCurrentCycle(BuildContext context, CalendarWindow cycle) {
    final formatDate = MaterialLocalizations.of(context).formatShortMonthDay;
    return '${formatDate(cycle.start)} – ${formatDate(cycle.endInclusive)}';
  }

  /// 가입자의 변경 사항은 서버에 저장하고 게스트는 예시 상태만 갱신한다.
  Future<void> _save() async {
    if (_saving || _name.text.trim().isEmpty || (_credit && _day == null)) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
    });
    final name = _name.text.trim();
    final color =
        '#${_selectedColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    try {
      PaymentMethod result;
      if (!widget.isMember) {
        result = PaymentMethod(
          id:
              widget.method?.id ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          name: name,
          type: _credit ? 'credit' : 'cash-like',
          closingDay: _credit ? _day : null,
          color: color,
        );
      } else if (widget.method != null) {
        result = await PaymentMethodRepository.instance.updatePaymentMethod(
          paymentMethodId: widget.method!.id,
          name: name,
          closingDay: _credit ? _day : null,
          color: color,
        );
      } else {
        if (_credit) {
          await PaymentMethodRepository.instance.createCreditCard(
            name: name,
            closingDay: _day!,
            color: color,
          );
        } else {
          await PaymentMethodRepository.instance.createCashLike(
            name: name,
            color: color,
          );
        }
        result = PaymentMethod(
          id: '',
          name: name,
          type: _credit ? 'credit' : 'cash-like',
          closingDay: _credit ? _day : null,
          color: color,
        );
      }
      if (widget.isMember) unawaited(CardReminders.instance.sync().catchError((Object _) {}));
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
    }
  }

  /// 카드 종류별 배치에 같은 저장 버튼을 사용한다.
  AppButton get _saveButton => AppButton(
    label: widget.method == null ? 'Add' : 'Save',
    variant: AppButtonVariant.wallet,
    onPressed: _saving || _name.text.trim().isEmpty || (_credit && _day == null)
        ? null
        : _save,
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        widget.method == null ? 'Add to wallet' : 'Edit a card',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyLargeStrong,
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 14),
                    AppSegmentedControl(
                      tone: AppSegmentedControlTone.wallet,
                      selectedIndex: _credit ? 0 : 1,
                      labels: const ['Credit card', 'Debit · Cash-like'],
                      onChanged: (index) {
                        if (widget.method != null) {
                          showAppToast(context, message: "Can't edit card type");
                          return;
                        }
                        setState(() => _credit = index == 0);
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Card name',
                      style: AppTypography.bodyMediumStrong.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppInput(
                      controller: _name,
                      hintText: '',
                      inputStyle: AppInputStyle.wallet,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _credit
                          ? 'No card number needed — just a name and a closing date.'
                          : 'No card number needed — just a name.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_credit) ...[
                      Text(
                        'Statement closing date',
                        style: AppTypography.bodyMediumStrong.copyWith(
                          color: AppTokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '!  Not your payment due date — see your statement',
                          style: AppTypography.bodyMediumStrong,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AppDaySelectionGrid(
                        itemCount: 31,
                        emptyHeight: 48,
                        itemBuilder: (context, index) {
                          final day = index + 1;
                          return GestureDetector(
                            onTap: () => setState(() => _day = day),
                            child: Container(
                              height: 48,
                              alignment: Alignment.topLeft,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: day == DateTime.now().day
                                    ? AppTokens.brandPurple
                                    : AppTokens.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: day == _day
                                    ? Border.all(
                                        color: _selectedColor,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              child: Text(
                                '$day',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: day == DateTime.now().day
                                      ? AppTokens.textInverse
                                      : AppTokens.textPrimary,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            Text(
                              'Current cycle',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppTokens.textSecondary,
                              ),
                            ),
                            // TODO: 카드 저장 전 미리보기는 API가 지원할 때 연결한다.
                            if (_currentCycle case final cycle?)
                              Text(
                                _formatCurrentCycle(context, cycle),
                                style: AppTypography.bodyMediumStrong,
                              )
                            else if (_cycleFailed)
                              TextButton(
                                onPressed: _loadCurrentCycle,
                                child: const Text('Try again'),
                              )
                            else if (_hasSavedCycle)
                              Text(
                                'Loading…',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No statement cycle — this card shows up by calendar month on your home and dashboard.',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppTokens.textBody,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Color',
                      style: AppTypography.bodyMediumStrong.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppColorPicker(
                      selected: _selectedColor,
                      onSelected: (color) =>
                          setState(() => _selectedColor = color),
                    ),
                    if (_failed)
                      Text(
                        'Unable to save. Please try again.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppTokens.statusDanger,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_credit) ...[
                      _saveButton,
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ),
              ),
              if (!_credit) ...[
                _saveButton,
                const SizedBox(height: AppSpacing.md),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
