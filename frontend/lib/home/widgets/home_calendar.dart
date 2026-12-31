// KO: 홈 달력 셀을 Simple·Detail 모드로 그리며 금액, 결제수단 점, 마감일과 선택 상태를 표시한다. | EN: Renders Home day cells in Simple and Detail modes, including amounts, payment dots, closing dates, and selection.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../calendar/calendar_controller.dart';
import '../../core/date_only.dart';
import '../../models/calendar_models.dart';
import '../home_format.dart';

/// 홈에 맞는 날짜 칸과 범례를 공통 월 달력에 제공한다.
class HomeCalendar extends StatelessWidget {
  const HomeCalendar({
    super.key,
    required this.month,
    required this.selectedDate,
    required this.view,
    required this.showSearch,
    required this.search,
    required this.onDateSelected,
    this.liveState,
    this.loading = false,
    this.matchedDates = const {},
  });
  final DateTime month, selectedDate;
  final int view;
  final bool showSearch;
  final String search;
  final ValueChanged<DateTime> onDateSelected;
  final CalendarState? liveState;
  final bool loading;
  final Set<DateTime> matchedDates;

  /// 현재 기간의 주 수에 맞춰 스와이프 영역 높이를 계산한다.
  double get gridHeight {
    final start = liveState?.window?.start ?? DateTime.utc(month.year, month.month);
    final end = liveState?.window?.endInclusive ?? DateTime.utc(month.year, month.month + 1).subtract(const Duration(days: 1));
    final weeks = ((start.weekday % 7) + end.difference(start).inDays + 1 + 6) ~/ 7;
    return 17 + weeks * (AppMonthCalendar.defaultDayHeight + AppMonthCalendar.defaultSpacing);
  }

  @override
  /// 홈의 날짜 표현을 공통 월 달력에 연결한다.
  Widget build(BuildContext context) => AppMonthCalendar(
    month: month,
    rangeStart: liveState?.window?.start,
    rangeEnd: liveState?.window?.endInclusive,
    selectedDate: selectedDate,
    onDateSelected: loading ? null : onDateSelected,
    isDateEnabled: _isSearchMatch,
    dayBuilder: (context, date, enabled, selected) => loading
        ? DecoratedBox(
            key: ValueKey('home-loading-day-${calendarDateKey(date)}'),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          )
        : AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            child: Opacity(
              key: ValueKey(view),
              opacity: enabled ? 1 : .35,
              child: SizedBox.expand(child: _selectionBorder(date, selected, _dayCell(date))),
            ),
          ),
  );

  /// 오늘을 제외한 선택일을 강조하며 마감일 색상도 안쪽에 보존한다.
  Widget _selectionBorder(DateTime date, bool selected, Widget child) {
    final today = DateUtils.isSameDay(date, DateTime.now());
    if (!selected || today) return child;
    final closing = liveState?.days[calendarDate(date)]?.closingCards ?? const <CalendarPaymentMethod>[];
    final closingColor = closing.isEmpty ? null : _methodColor(closing.first.color);
    return DecoratedBox(
      key: Key('home-selected-${date.year}-${date.month}-${date.day}'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: AppPalette.accentBlue, width: 1.5), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: closingColor == null || closingColor == AppPalette.accentBlue ? child : Stack(fit: StackFit.passthrough, children: [
        child,
        Positioned.fill(left: 2, top: 2, right: 2, bottom: 2, child: IgnorePointer(child: DecoratedBox(key: const Key('home-selected-closing-border'), decoration: BoxDecoration(border: Border.all(color: closingColor, width: 1.5), borderRadius: BorderRadius.circular(AppRadius.md - 2))))),
      ]),
    );
  }

  /// 검색 중에는 현재 필터와 검색어가 일치하는 날짜만 선택할 수 있다.
  bool _isSearchMatch(DateTime date) {
    if (!showSearch || search.trim().isEmpty) return true;
    return matchedDates.contains(calendarDate(date));
  }

  /// 서버가 반환한 색상 문자열을 표시용 색상으로 변환한다.
  Color _methodColor(String? value) {
    if (value == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) return AppTokens.textSecondary;
    return Color(int.parse('FF${value.substring(1)}', radix: 16));
  }

  /// 서버의 날짜별 지출, 결제수단과 마감일을 현재 달력 칸에 표시한다.
  Widget _dayCell(DateTime date) {
    final day = liveState?.days[calendarDate(date)];
    final today = DateUtils.isSameDay(date, DateTime.now());
    final future = calendarDate(date).isAfter(calendarDate(DateTime.now()));
    final closing = day?.closingCards ?? const <CalendarPaymentMethod>[];
    final payday = day?.income.any((item) => item.incomeType == 'paycheck') ?? false;
    final dots = day?.dots ?? const <CalendarTransactionDot>[];
    final receivedIncome = day?.receivedIncomeCents ?? 0;
    final textColor = today ? AppTokens.textInverse : AppTokens.textPrimary;
    return Container(
      key: Key('home-day-${date.year}-${date.month}-${date.day}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(color: today ? AppTokens.brandPurple : payday ? AppTokens.brandLime.withValues(alpha: .4) : future ? AppTokens.background : AppTokens.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
      foregroundDecoration: closing.isNotEmpty ? BoxDecoration(border: Border.all(color: _methodColor(closing.first.color), width: 1.5), borderRadius: BorderRadius.circular(AppRadius.md)) : future && !payday ? BoxDecoration(border: Border.all(color: AppTokens.borderSubtle), borderRadius: BorderRadius.circular(AppRadius.md)) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${date.day}', style: AppTypography.caption.copyWith(color: today ? AppTokens.textInverse : future && !payday && closing.isEmpty ? AppTokens.textDisabled : AppTokens.textSecondary)),
        if ((day?.spendingCents ?? 0) != 0 && view == 1) ...[
          const SizedBox(height: 2),
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(formatHomeMoney(day!.spendingCents), style: AppTypography.caption.copyWith(color: textColor)))),
        ],
        if (receivedIncome > 0) ...[
          const SizedBox(height: 2),
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('+${formatHomeMoney(receivedIncome)}', key: Key('home-income-${date.year}-${date.month}-${date.day}'), style: AppTypography.caption.copyWith(color: textColor)))),
        ],
        if (dots.isNotEmpty) ...[
          const SizedBox(height: 2),
          SingleChildScrollView(scrollDirection: Axis.horizontal, physics: const NeverScrollableScrollPhysics(), child: Row(mainAxisSize: MainAxisSize.min, children: [for (final dot in dots) Padding(padding: const EdgeInsets.only(right: 3), child: Container(width: 6, height: 6, decoration: BoxDecoration(color: _methodColor(dot.color), shape: BoxShape.circle)))])),
        ],
      ]),
    );
  }

  /// 실제 선택된 결제수단과 서버에서 제공한 마감일 범례를 표시한다.
  Widget legend() {
    final state = liveState;
    final methods = state?.paymentMethods.where((method) => state.selectedCardId == null || method.id == state.selectedCardId).toList() ?? const <CalendarPaymentMethod>[];
    final closing = methods.where((method) => method.isCredit).toList();
    if (view == 0) {
      if (closing.isEmpty) return const SizedBox.shrink();
      return Row(children: [Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: Border.all(color: _methodColor(closing.first.color), width: 1.5))), const SizedBox(width: 5), Flexible(child: Text('Closing day', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary), overflow: TextOverflow.ellipsis))]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final method in methods) ...[_legendItem(method.name, _methodColor(method.color)), const SizedBox(width: AppSpacing.md)],
        if (state?.period?.mode == 'all' && state!.days.values.any((day) => day.income.any((income) => income.incomeType == 'paycheck'))) _legendItem('Payday', AppTokens.brandLime),
      ])),
      const SizedBox(height: 6),
      Row(children: [
        if (closing.isNotEmpty) ...[for (final method in closing) Padding(padding: const EdgeInsets.only(right: 2), child: Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: Border.all(color: _methodColor(method.color), width: 1.5)))), const SizedBox(width: 3), Text('Closing day', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary)), const SizedBox(width: AppSpacing.md)],
        Container(width: 10, height: 10, decoration: BoxDecoration(color: AppTokens.brandPurple, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 5), Text('Today', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary)),
      ]),
    ]);
  }

  /// 범례 한 항목의 색 점과 이름을 배치한다.
  Widget _legendItem(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: AppTypography.caption.copyWith(color: AppTokens.textSecondary),
      ),
    ],
  );
}
