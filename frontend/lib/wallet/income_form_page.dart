// KO: 수입 유형·금액·출처·입금일·반복 일정을 입력받고 수입 등록 또는 예정 급여 수정·삭제를 처리한다. | EN: Handles income type, amount, source, date, and recurrence fields for new income and editing or deleting a planned paycheck.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/closing_day_picker.dart';
import '../design_system/components.dart';
import '../design_system/date_picker_sheet.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/income_models.dart';
import '../models/payment_method.dart';
import 'widgets/wallet_delete_button.dart';
import 'widgets/wallet_delete_dialog.dart';

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// 수입 추가, 예정 급여 편집, 입금 확인에 같은 폼을 사용한다.
class IncomeFormPage extends StatefulWidget {
  const IncomeFormPage({
    super.key,
    required this.onSave,
    this.methods = const [],
    this.plan,
  }) : isEditingPaycheck = false, onUpdatePlan = null, onDeletePlan = null;

  /// 지갑에서 고른 급여 규칙을 실제 입금과 별도로 편집한다.
  const IncomeFormPage.editPaycheck({
    super.key,
    required IncomePlan this.plan,
    required this.onUpdatePlan,
    required this.onDeletePlan,
  }) : isEditingPaycheck = true, methods = const [], onSave = null;

  final List<PaymentMethod> methods;
  final IncomePlan? plan;
  final bool isEditingPaycheck;
  final Future<void> Function(PaycheckPlanInput)? onUpdatePlan;
  final Future<void> Function()? onDeletePlan;
  final Future<void> Function(IncomeRecordInput)? onSave;

  @override
  /// 현재 입력과 저장 상태를 만든다.
  State<IncomeFormPage> createState() => _IncomeFormPageState();
}

class _IncomeFormPageState extends State<IncomeFormPage> {
  static const _types = ['Paycheck', 'Cashback', 'Other'];
  static const _repeatLabels = ['Monthly', 'Biweekly', 'Weekly', 'Irregular'];
  static const _repeatValues = ['monthly', 'biweekly', 'weekly', 'never'];
  static const _weeklyIndex = 2;
  late final TextEditingController _amount;
  late DateTime _date;
  int _type = 0;
  int _repeat = 3;
  int? _paydayWeekday;
  String _from = '';
  String _note = '';
  String? _paymentMethodId;
  bool _saving = false;
  bool _failed = false;

  /// 홈의 입금 확인은 금액만 입력받는 흐름이다.
  bool get _confirming => widget.plan != null && !widget.isEditingPaycheck;

  @override
  /// 급여 편집은 원래 예정일로, 입금 확인은 영업일로 조정된 날짜로 시작한다.
  void initState() {
    super.initState();
    final plan = widget.plan;
    final cents = plan?.amountCents;
    _amount = TextEditingController(
      text: cents == null
          ? ''
          : '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}',
    );
    _date = (widget.isEditingPaycheck ? plan?.expectedDate : plan?.displayDate)
        ?? DateUtils.dateOnly(DateTime.now());
    _from = plan?.fromName ?? '';
    if (widget.isEditingPaycheck && plan != null) {
      _note = plan.memo ?? '';
      final repeat = _repeatValues.indexOf(plan.frequency);
      if (repeat >= 0) _repeat = repeat;
    }
  }

  @override
  /// 화면을 닫을 때 금액 입력을 정리한다.
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// 부동소수점 반올림 없이 입력한 달러를 센트 정수로 바꾼다.
  int? get _amountCents {
    final parts = _amount.text.split('.');
    return int.tryParse(
      '${parts.first}${parts.length == 1 ? '00' : parts.last.padRight(2, '0')}',
    );
  }

  /// 서버 계약에서 유형별 필수값을 채웠을 때만 저장을 연다.
  bool get _canSave =>
      (_amountCents ?? 0) > 0 &&
      (_confirming ||
          switch (_type) {
            0 => _from.isNotEmpty,
            1 => _paymentMethodId != null,
            _ => true,
          });

  /// 주간 급여에만 별도의 정기 요일을 적용한다.
  bool get _isWeekly =>
      !_confirming && _type == 0 && _repeatValues[_repeat] == 'weekly';

  /// 추가는 오늘, 편집은 원래 예정일의 요일을 기본으로 사용한다.
  int get _weeklyDay => _paydayWeekday ?? (widget.isEditingPaycheck ? _date.weekday : DateTime.now().weekday);

  /// 요일을 바꿨을 때만 기존 예정일을 기준으로 다음 해당 요일을 찾는다.
  DateTime get _nextPaycheckDate => _isWeekly
      ? DateTime.utc(_date.year, _date.month, _date.day + (_weeklyDay - _date.weekday) % DateTime.daysPerWeek)
      : _date;

  /// 실제 입금일에 가장 가까운 정기 요일을 이번 회차의 원래 예정일로 사용한다.
  DateTime _weeklyExpectedDate(DateTime receivedDate) {
    final offset = (_weeklyDay - receivedDate.weekday + 3) % 7 - 3;
    return DateTime.utc(receivedDate.year, receivedDate.month, receivedDate.day + offset);
  }

  /// 실패하면 현재 입력을 유지하고 같은 화면에서 다시 저장할 수 있게 한다.
  Future<void> _save() async {
    if (_saving || !_canSave) return;
    final save = widget.onSave;
    final update = widget.onUpdatePlan;
    if (save == null && update == null) {
      showComingSoonToast(context);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final amountCents = _amountCents!;
      final memo = _note.isEmpty ? null : _note;
      if (update != null) {
        final repeat = _repeatValues[_repeat];
        await update(PaycheckPlanInput(
          amountCents: amountCents,
          expectedDate: _nextPaycheckDate,
          frequency: repeat == 'never' ? 'once' : repeat,
          fromName: _from,
          memo: memo,
        ));
      } else {
        // Weekly 추가에는 실제 입금일 입력란이 없으므로 저장하는 날로 기록한다.
        final receivedDate = _isWeekly ? DateUtils.dateOnly(DateTime.now()) : _date;
        await save!(IncomeRecordInput(
          type: _types[_type].toLowerCase(),
          amountCents: amountCents,
          date: receivedDate,
          frequency: _type == 0 ? _repeatValues[_repeat] : 'never',
          expectedDate: _isWeekly ? _weeklyExpectedDate(receivedDate) : null,
          fromName: _type == 0 ? _from : null,
          paymentMethodId: _type == 1 ? _paymentMethodId : null,
          memo: memo,
        ));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  /// 저장된 예정 수입의 이름과 금액을 보여주고 삭제 여부를 확인한다.
  Future<void> _confirmDelete(IncomePlan plan, Future<void> Function() onDelete) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final dollars = MaterialLocalizations.of(context).formatDecimal(plan.amountCents ~/ 100);
    final cents = (plan.amountCents % 100).toString().padLeft(2, '0');
    final name = plan.fromName?.trim();
    final summary = '${name == null || name.isEmpty ? 'Paycheck' : name} +\$$dollars.$cents';
    final deleted = await showWalletDeleteDialog(
      context,
      title: 'Delete this income?',
      summary: summary,
      description: 'Future paydays will stop. Past paychecks stay in your history.',
      failureMessage: 'Unable to delete this income. Please try again.',
      onDelete: onDelete,
    );
    if (mounted && deleted == true) Navigator.of(context).pop(true);
  }

  /// 실제 입금일과 예정일은 같은 날짜 휠을 쓰되 예정일은 미래 날짜도 허용한다.
  Future<void> _pickDate() async {
    final picked = await AppDatePickerSheet.show(
      context,
      initial: _date,
      subtitle: 'When does it come in?',
      allowFuture: widget.isEditingPaycheck,
      footer: _type == 0 && !_isWeekly && _repeatValues[_repeat] != 'never'
          ? 'Later paydays repeat from this date'
          : null,
    );
    if (mounted && picked != null) {
      setState(() {
        _date = picked;
        if (widget.isEditingPaycheck) _paydayWeekday = null;
      });
    }
  }

  /// Weekly를 누르면 요일을 먼저 고르고 Done에서 주기와 요일을 함께 확정한다.
  Future<void> _selectRepeat(int index) async {
    if (_saving) return;
    if (index != _weeklyIndex) {
      setState(() => _repeat = index);
      return;
    }
    final weekday = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppTokens.background,
      barrierColor: AppTokens.overlayDim,
      builder: (_) => _IncomePaydaySheet(initial: _weeklyDay),
    );
    if (mounted && weekday != null) {
      setState(() {
        _repeat = _weeklyIndex;
        _paydayWeekday = weekday;
      });
    }
  }

  /// 지급처와 메모는 공통 입력을 쓰는 같은 형태의 시트로 편집한다.
  Future<void> _editText({
    required String title,
    required String value,
    required ValueChanged<String> onSave,
  }) async {
    final edited = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppTokens.background,
      barrierColor: AppTokens.overlayDim,
      builder: (_) => _IncomeTextSheet(title: title, value: value),
    );
    if (mounted && edited != null) setState(() => onSave(edited));
  }

  @override
  /// 금액과 유형에 맞는 입력을 보여주고 저장 버튼을 아래에 둔다.
  Widget build(BuildContext context) {
    final confirming = _confirming;
    final fixedType = widget.plan != null;
    final dateLabel = MaterialLocalizations.of(context).formatMediumDate(_date);
    final secondary = AppTypography.bodyLarge.copyWith(
      color: AppTokens.textBody,
    );
    return PopScope(
      canPop: !_saving,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: AppTokens.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppBackButton(
                            onPressed: () {
                              if (!_saving) Navigator.of(context).maybePop();
                            },
                          ),
                        ),
                        Text(
                          widget.isEditingPaycheck ? 'Edit an income' : 'Add income',
                          style: AppTypography.bodyLargeStrong,
                        ),
                        if (widget.onDeletePlan case final onDelete?)
                          Align(
                            alignment: Alignment.centerRight,
                            child: WalletDeleteButton(
                              label: 'Delete income',
                              onPressed: _saving ? null : () => _confirmDelete(widget.plan!, onDelete),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.lg,
                      ),
                      children: [
                        _label('Type'),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            for (var i = 0; i < _types.length; i++)
                              if (!fixedType || i == 0)
                                AppChip(
                                  label: _types[i],
                                  selected: _type == i,
                                  onTap: _saving || fixedType
                                      ? null
                                      : () => setState(() => _type = i),
                                ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'How much came in?',
                          style: AppTypography.heading2,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TextField(
                          controller: _amount,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: AppTypography.displayLarge,
                          cursorColor: AppTokens.brandPurple,
                          inputFormatters: [
                            TextInputFormatter.withFunction(
                              (previous, next) =>
                                  RegExp(r'^\d*(\.\d{0,2})?$')
                                      .hasMatch(next.text)
                                  ? next
                                  : previous,
                            ),
                          ],
                          decoration: InputDecoration(
                            // 금액이 비고 포커스가 없어도 접두사를 표시한다.
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            prefixText: '+\$',
                            prefixStyle: AppTypography.displayLarge,
                            hintText: '0.00',
                            hintStyle: AppTypography.displayLarge,
                            border: InputBorder.none,
                            isCollapsed: true,
                          ),
                          onChanged: (_) => setState(() => _failed = false),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        if (_type == 0)
                          _field(
                            'From',
                            _from.isEmpty ? 'Add a name' : _from,
                            secondary,
                            _from.isNotEmpty,
                            confirming
                                ? null
                                : () => _editText(
                                    title: 'From',
                                    value: _from,
                                    onSave: (text) => _from = text,
                                  ),
                          ),
                        if (_type == 1) ...[
                          _label('Applied to'),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              for (final method in widget.methods)
                                AppChip(
                                  label: method.name,
                                  selected: method.id == _paymentMethodId,
                                  leadingColor: Color(
                                    int.parse(
                                          method.color.substring(1),
                                          radix: 16,
                                        ) |
                                        0xFF000000,
                                  ),
                                  onTap: _saving
                                      ? null
                                      : () => setState(
                                          () => _paymentMethodId = method.id,
                                        ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        if (_isWeekly)
                          _field(
                            'Payday',
                            'Every ${_weekdayNames[_weeklyDay - 1]}',
                            secondary,
                            true,
                            () => _selectRepeat(_weeklyIndex),
                          )
                        else
                          _field(
                            'Date',
                            dateLabel,
                            secondary,
                            true,
                            confirming ? null : _pickDate,
                          ),
                        if (!confirming)
                          _field(
                            'Note',
                            _note.isEmpty ? 'Add a note' : _note,
                            secondary,
                            _note.isNotEmpty,
                            () => _editText(
                              title: 'Note',
                              value: _note,
                              onSave: (text) => _note = text,
                            ),
                          ),
                        if (!confirming && _type == 0) ...[
                          const SizedBox(height: AppSpacing.lg),
                          _label('Repeats'),
                          const SizedBox(height: 10),
                          AppSegmentedControl(
                            labels: _repeatLabels,
                            selectedIndex: _repeat,
                            tone: AppSegmentedControlTone.incomeRepeat,
                            onChanged: _selectRepeat,
                          ),
                          if (!_isWeekly &&
                              _repeatValues[_repeat] != 'never') ...[
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'Later paydays repeat from this date.',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppTokens.textSecondary,
                              ),
                            ),
                          ],
                        ],
                        if (!confirming) ...[
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            decoration: BoxDecoration(
                              color: AppTokens.brandLime,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.md,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              _type == 1
                                  ? 'Cashback on a credit card lowers that card’s cycle total.'
                                  : 'Income is tracked on its own — it never changes your card bills.',
                              style: AppTypography.bodyMediumStrong,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        'Unable to save income. Please try again.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppTokens.statusDanger,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(
                      top: AppSpacing.sm,
                      bottom: AppSpacing.md,
                    ),
                    child: AppButton(
                      label: _saving ? 'Saving…' : 'Save income',
                      variant: _canSave
                          ? AppButtonVariant.wallet
                          : AppButtonVariant.disabled,
                      onPressed: _canSave && !_saving ? _save : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 선택 영역에는 레퍼런스의 공통 보조 제목 스타일을 사용한다.
  Widget _label(String text) => Text(
    text,
    style: AppTypography.bodyMediumStrong.copyWith(
      color: AppTokens.textSecondary,
    ),
  );

  /// 가변 길이 값은 오른쪽에서 말줄임으로 표시한다.
  Widget _field(
    String label,
    String value,
    TextStyle labelStyle,
    bool filled,
    VoidCallback? onTap,
  ) => InkWell(
    onTap: _saving ? null : onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Text(label, style: labelStyle),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: filled
                  ? AppTypography.bodyLargeStrong
                  : AppTypography.bodyLarge.copyWith(
                      color: AppTokens.textSecondary,
                    ),
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right,
              size: 16,
              color: AppTokens.textSecondary,
            ),
        ],
      ),
    ),
  );
}

/// 지급처와 메모에 공통 입력과 저장 버튼을 제공한다.
class _IncomeTextSheet extends StatefulWidget {
  const _IncomeTextSheet({required this.title, required this.value});
  final String title, value;

  @override
  /// 시트가 입력 컨트롤러의 생명주기를 관리한다.
  State<_IncomeTextSheet> createState() => _IncomeTextSheetState();
}

class _IncomeTextSheetState extends State<_IncomeTextSheet> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  /// 시트를 닫을 때 입력 컨트롤러를 정리한다.
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 키보드와 버튼에서 같은 입력값을 반환한다.
  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  /// 키보드가 열려도 입력과 Done 버튼을 스크롤할 수 있게 한다.
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Text(widget.title, style: AppTypography.heading3),
          AppInput(
            controller: _controller,
            hintText: widget.title,
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
          AppButton(
            label: 'Done',
            variant: AppButtonVariant.wallet,
            onPressed: _submit,
          ),
        ],
      ),
    ),
  );
}

/// 주간 급여에 적용할 요일을 일요일부터 선택한다.
class _IncomePaydaySheet extends StatefulWidget {
  const _IncomePaydaySheet({required this.initial});
  final int initial;

  @override
  /// 시트 안에서 임시 선택을 유지한다.
  State<_IncomePaydaySheet> createState() => _IncomePaydaySheetState();
}

class _IncomePaydaySheetState extends State<_IncomePaydaySheet> {
  late int _selected = widget.initial;

  @override
  /// 예정일 조회 전에는 사용자가 고른 정기 요일을 요약한다.
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text('Payday', style: AppTypography.heading3),
              Text(
                'Which day do you get paid?',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppPalette.neutral600,
                ),
              ),
            ],
          ),
          AppDaySelectionGrid(
            itemCount: DateTime.daysPerWeek,
            spacing: AppSpacing.sm,
            itemBuilder: (context, index) {
              final day = index == 0 ? DateTime.sunday : index;
              final name = _weekdayNames[day - 1];
              return AppDaySelectionTile(
                key: ValueKey('payday-weekday-$day'),
                label: name[0],
                semanticLabel: name,
                selected: day == _selected,
                today: false,
                circular: true,
                onTap: () => setState(() => _selected = day),
              );
            },
          ),
          Text(
            'Repeats every ${_weekdayNames[_selected - 1]}',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppTokens.textSecondary,
            ),
          ),
          AppButton(
            label: 'Done',
            variant: AppButtonVariant.wallet,
            onPressed: () => Navigator.of(context).pop(_selected),
          ),
        ],
      ),
    ),
  );
}
