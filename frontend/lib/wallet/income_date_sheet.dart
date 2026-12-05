import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../calendar/calendar_dates.dart';
import '../calendar/calendar_models.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// 실제 입금일을 고르면서 달력에 이미 기록된 수입과 지출을 확인한다.
class IncomeDateSheet extends StatefulWidget {
  const IncomeDateSheet({
    super.key,
    required this.initial,
    required this.repeating,
    this.allowFuture = false,
    this.loadCalendar,
  });

  final DateTime initial;
  final bool repeating;
  final bool allowFuture;
  final Future<CalendarPeriod> Function(DateTime)? loadCalendar;

  @override
  /// 표시 월과 임시 날짜 선택을 유지한다.
  State<IncomeDateSheet> createState() => _IncomeDateSheetState();
}

class _IncomeDateSheetState extends State<IncomeDateSheet> {
  final _today = calendarDate(DateTime.now());
  late DateTime _selected = calendarDate(widget.initial);
  late DateTime _month = DateTime.utc(_selected.year, _selected.month);
  late Future<Map<DateTime, CalendarDay>> _days = _loadDays(_month);

  /// 첫 주에 옅게 표시할 이전 달 기록도 같은 달력 API에서 조회한다.
  Future<Map<DateTime, CalendarDay>> _loadDays(DateTime month) async {
    final load = widget.loadCalendar;
    if (load == null) return {};
    final periods = await Future.wait<CalendarPeriod?>([
      load(month),
      if (month.weekday != DateTime.sunday)
        load(DateTime.utc(month.year, month.month - 1)).then<CalendarPeriod?>(
          (period) => period,
          onError: (Object _) => null,
        ),
    ]);
    return {
      for (final period in periods)
        if (period != null) ...period.days,
    };
  }

  /// 월이 바뀔 때만 새 데이터를 조회하고 날짜 선택은 별도로 유지한다.
  void _changeMonth(DateTime month) {
    if (month == _month) return;
    _month = month;
    _days = _loadDays(month);
  }

  /// Today와 날짜 칸은 Done을 누르기 전까지 시트 내부에만 반영한다.
  void _select(DateTime date) => setState(() {
    _selected = calendarDate(date);
    _changeMonth(DateTime.utc(date.year, date.month));
  });

  @override
  /// 상세 날짜 칸을 공통 그리드에 넣고 조회 전에도 입금일 선택을 열어 둔다.
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.only(bottom: 44),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.lg,
        children: [
          Container(
            width: AppSpacing.fourXL,
            height: AppSpacing.xs,
            decoration: BoxDecoration(
              color: AppTokens.borderSubtle,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text('Date', style: AppTypography.heading3),
                      Text(
                        'When does it come in?',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppPalette.neutral600,
                        ),
                      ),
                    ],
                  ),
                ),
                AppChip(
                  label: 'Today',
                  selected: false,
                  onTap: () => _select(_today),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _monthArrow(
                previous: true,
                onTap: () => setState(
                  () =>
                      _changeMonth(DateTime.utc(_month.year, _month.month - 1)),
                ),
              ),
              Expanded(
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(_month),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyLargeStrong,
                ),
              ),
              _monthArrow(
                previous: false,
                onTap: widget.allowFuture || _month.isBefore(DateTime.utc(_today.year, _today.month))
                    ? () => setState(
                        () => _changeMonth(
                          DateTime.utc(_month.year, _month.month + 1),
                        ),
                      )
                    : null,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: FutureBuilder<Map<DateTime, CalendarDay>>(
              future: _days,
              builder: (context, snapshot) {
                final days = snapshot.connectionState == ConnectionState.done
                    ? snapshot.data
                    : null;
                return AppMonthCalendar(
                  month: _month,
                  selectedDate: _selected,
                  lastDate: widget.allowFuture ? null : _today,
                  dayHeight: 56,
                  weekdayGap: AppSpacing.sm,
                  showLeadingDate: (date) {
                    final day = days?[calendarDate(date)];
                    return day != null &&
                        (day.spendingCents != 0 ||
                            day.income.isNotEmpty ||
                            day.dots.isNotEmpty ||
                            day.closingCards.isNotEmpty);
                  },
                  onDateSelected: _select,
                  dayBuilder: (context, date, enabled, selected) =>
                      _IncomeDateCell(
                        date: date,
                        details: days?[calendarDate(date)],
                        today: DateUtils.isSameDay(date, _today),
                        future: calendarDate(date).isAfter(_today),
                        leading: date.month != _month.month,
                        selected: selected,
                      ),
                );
              },
            ),
          ),
          if (widget.repeating)
            Text(
              'Later paydays repeat from this date',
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

  /// 홈의 공통 화살표 SVG를 원형 월 이동 버튼에 표시한다.
  Widget _monthArrow({required bool previous, VoidCallback? onTap}) => Tooltip(
    message: previous ? 'Previous month' : 'Next month',
    child: Material(
      color: AppTokens.surface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Center(
            child: SvgPicture.asset(
              previous
                  ? 'assets/home/imgMonthPickerPrev.svg'
                  : 'assets/home/imgMonthPickerNext.svg',
              colorFilter: ColorFilter.mode(
                onTap == null ? AppTokens.textDisabled : AppTokens.textPrimary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 날짜 선택 시트의 56px 상세 날짜 칸이다.
class _IncomeDateCell extends StatelessWidget {
  const _IncomeDateCell({
    required this.date,
    required this.details,
    required this.today,
    required this.future,
    required this.leading,
    required this.selected,
  });

  final DateTime date;
  final CalendarDay? details;
  final bool today, future, leading, selected;

  /// 달력이 내려준 카드 색을 사용하고 색이 빠진 카드는 공통 보조색을 쓴다.
  Color _methodColor(String? value) {
    final rgb = value != null && value.startsWith('#') && value.length == 7
        ? int.tryParse(value.substring(1), radix: 16)
        : null;
    return rgb == null ? AppTokens.textSecondary : Color(0xFF000000 | rgb);
  }

  /// 짧은 날짜 칸에서 금액을 달러 또는 천 단위로 표시한다.
  String _compactAmount(int cents, {required bool income}) {
    final amount = cents.abs();
    final digits = amount >= 100000
        ? '${(amount / 100000).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}k'
        : amount < 100
        ? (amount / 100).toStringAsFixed(2)
        : ((amount + 50) ~/ 100).toString();
    return '${cents < 0 ? '-' : ''}${income ? '+' : '\$'}$digits';
  }

  /// 좁은 칸에서도 금액과 날짜의 배치를 유지한다.
  Widget _text(String value, TextStyle style) => Flexible(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(value, style: style),
    ),
  );

  @override
  /// 오늘, 선택일, 카드 마감일과 급여를 각 날짜의 상태에 맞게 그린다.
  Widget build(BuildContext context) {
    final payday =
        details?.income.any((income) => income.incomeType == 'paycheck') ??
        false;
    final closing = details?.closingCards.firstOrNull;
    final spending = details?.spendingCents ?? 0;
    final income = details?.receivedIncomeCents ?? 0;
    final textColor = today ? AppTokens.textInverse : AppTokens.textPrimary;
    final dayColor = today
        ? AppTokens.textInverse
        : payday || selected
        ? AppTokens.textPrimary
        : future && closing == null
        ? AppTokens.textDisabled
        : AppTokens.textSecondary;
    final border = selected
        ? const BorderSide(
            color: AppComponentColors.onboardingSheetOverlay,
            width: 2,
          )
        : closing != null
        ? BorderSide(color: _methodColor(closing.color), width: 1.5)
        : future && !payday
        ? const BorderSide(color: AppTokens.borderSubtle)
        : BorderSide.none;
    final dots = [
      for (final dot in details?.dots ?? const <CalendarTransactionDot>[])
        _methodColor(dot.color),
      if (payday) AppTokens.brandLime,
    ];
    final radius = BorderRadius.circular(AppRadius.md);
    return Opacity(
      opacity: leading ? .30 : 1,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: today
              ? AppTokens.brandPurple
              : payday
              ? AppTokens.brandLime.withValues(alpha: .45)
              : future
              ? AppTokens.background
              : AppTokens.surface,
          borderRadius: radius,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.fromBorderSide(border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            _text(
              '${date.day}',
              AppTypography.caption.copyWith(color: dayColor, height: 1.17),
            ),
            if (spending != 0)
              _text(
                _compactAmount(spending, income: false),
                AppTypography.caption.copyWith(color: textColor),
              ),
            if (income > 0)
              _text(
                _compactAmount(income, income: true),
                AppTypography.caption.copyWith(color: textColor, height: 1.17),
              )
            else if (dots.isNotEmpty)
              SizedBox(
                height: 6,
                child: ClipRect(
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final color in dots)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 6),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
