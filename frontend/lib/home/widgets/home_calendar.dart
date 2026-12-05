import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../calendar/calendar_controller.dart';
import '../../calendar/calendar_dates.dart';
import '../../calendar/calendar_models.dart';
import '../home_format.dart';
import '../home_preview_data.dart';
import '../home_transaction_models.dart';
import '../home_transaction_data.dart';

/// 홈에 맞는 날짜 칸과 범례를 공통 월 달력에 제공한다.
class HomeCalendar extends StatelessWidget {
  const HomeCalendar({
    super.key,
    required this.month,
    required this.selectedDate,
    required this.card,
    required this.view,
    required this.showSearch,
    required this.search,
    required this.onDateSelected,
    this.liveState,
    this.matchedDates = const {},
    this.deletedPreviewTransactions = const {},
  });
  final DateTime month, selectedDate;
  final int card, view;
  final bool showSearch;
  final String search;
  final ValueChanged<DateTime> onDateSelected;
  final CalendarState? liveState;
  final Set<DateTime> matchedDates;
  final Set<(DateTime, String)> deletedPreviewTransactions;

  /// 현재 기간의 주 수에 맞춰 스와이프 영역 높이를 계산한다.
  double get gridHeight {
    final start = liveState?.window?.start ?? DateTime.utc(month.year, month.month);
    final end = liveState?.window?.endInclusive ?? DateTime.utc(month.year, month.month + 1).subtract(const Duration(days: 1));
    final weeks = ((start.weekday % 7) + end.difference(start).inDays + 1 + 6) ~/ 7;
    return 17 + 4 + weeks * 60 + (weeks - 1) * 4;
  }

  @override
  /// 홈의 날짜 표현을 공통 월 달력에 연결한다.
  Widget build(BuildContext context) => AppMonthCalendar(
    month: month,
    rangeStart: liveState?.window?.start,
    rangeEnd: liveState?.window?.endInclusive,
    selectedDate: selectedDate,
    onDateSelected: onDateSelected,
    isDateEnabled: _isSearchMatch,
    dayBuilder: (context, date, enabled, selected) => AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
      switchInCurve: Curves.easeInOut,
      switchOutCurve: Curves.easeInOut,
      child: Opacity(
        key: ValueKey(view),
        opacity: enabled ? 1 : .35,
        child: SizedBox.expand(child: _selectionBorder(date, selected, liveState == null ? _dayCell(context, date, enabled, selected) : _liveDayCell(context, date, enabled, selected))),
      ),
    ),
  );

  /// 오늘을 제외한 선택일을 강조하며 마감일 색상도 안쪽에 보존한다.
  Widget _selectionBorder(DateTime date, bool selected, Widget child) {
    final today = liveState == null ? date.year == 2026 && date.month == 8 && date.day == 24 : DateUtils.isSameDay(date, DateTime.now());
    if (!selected || today) return child;
    final closing = liveState?.days[calendarDate(date)]?.closingCards ?? const <CalendarPaymentMethod>[];
    final previewClosing = liveState == null && date.year == 2026 && date.month == 8 && (date.day == 5 || date.day == 15);
    final closingColor = closing.isNotEmpty ? _methodColor(closing.first.color) : previewClosing ? (date.day == 5 ? AppPalette.accentBlue : AppPalette.accentSky) : null;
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
    if (liveState != null) return matchedDates.contains(calendarDate(date));
    final query = search.trim().toLowerCase();
    return date.year == 2026 && date.month == 8 && HomePreviewData.searchItems.any((item) => item.day == date.day && !deletedPreviewTransactions.contains((DateUtils.dateOnly(date), item.transactionId)) && (card == 0 || item.card == card) && (item.name.toLowerCase().contains(query) || item.store.toLowerCase().contains(query)));
  }

  /// 서버가 반환한 색상 문자열을 표시용 색상으로 변환한다.
  Color _methodColor(String? value) {
    if (value == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) return AppTokens.textSecondary;
    return Color(int.parse('FF${value.substring(1)}', radix: 16));
  }

  /// 서버의 날짜별 지출, 결제수단과 마감일을 현재 달력 칸에 표시한다.
  Widget _liveDayCell(BuildContext context, DateTime date, bool enabled, bool selected) {
    final day = liveState!.days[calendarDate(date)];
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

  /// 선택일·급여일·마감일과 보기 모드에 따라 날짜 칸을 구분한다.
  Widget _dayCell(
    BuildContext context,
    DateTime date,
    bool enabled,
    bool selected,
  ) {
    final previewMonth = date.year == 2026 && date.month == 8;
    final hasDeleted = deletedPreviewTransactions.any((entry) => DateUtils.isSameDay(entry.$1, date));
    final remaining = hasDeleted ? previewHomeTransactions(date, card).where((transaction) => !deletedPreviewTransactions.contains((DateUtils.dateOnly(date), transaction.id))).toList() : <HomeTransactionData>[];
    final remainingCents = remaining.fold<int>(0, (sum, transaction) => sum + transaction.cents);
    final dayAmount = previewMonth
        ? HomePreviewData.dailyAmounts[date.day]
        : null;
    final payday = previewMonth && date.day == 1;
    final closing = previewMonth && date.day == 15;
    final today = previewMonth && date.day == 24;
    final future = previewMonth && date.day > 24;
    final dayDots = hasDeleted ? [for (final transaction in remaining) transaction.method.color, if (previewMonth && date.day == 1) AppTokens.brandLime.withValues(alpha: .50)] : previewMonth
        ? HomePreviewData.dailyDots[date.day] ?? const <Color>[]
        : const <Color>[];
    final visibleDots = card == 0
        ? dayDots
        : dayDots
              .where((color) => color == HomePreviewData.cardColors[card])
              .toList();
    final borderColor = date.day == 5 && previewMonth
        ? AppPalette.accentBlue
        : closing
        ? AppPalette.accentSky
        : future
        ? AppTokens.borderSubtle
        : null;
    final dayLabel = Text(
      '${date.day}',
      maxLines: 1,
      style: (view == 0 ? AppTypography.bodyMedium : AppTypography.caption)
          .copyWith(
            color: today
                ? AppTokens.textInverse
                : closing
                ? AppTokens.textPrimary
                : future
                ? AppTokens.textDisabled
                : AppTokens.textSecondary,

            height: view == 0 ? 1.5 : null,
          ),
    );
    return Container(
      key: Key('home-day-${date.day}'),
      padding: closing
          ? const EdgeInsets.fromLTRB(6, 6, 6, AppSpacing.xs)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        color: today
            ? AppTokens.brandPurple
            : payday || closing
            ? AppTokens.brandLime.withValues(alpha: .4)
            : future
            ? AppTokens.background
            : AppTokens.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      // 테두리를 겹쳐 그려 60px 칸 안의 Figma 패딩을 줄이지 않는다.
      foregroundDecoration: borderColor == null
          ? null
          : BoxDecoration(
              border: Border.all(
                color: borderColor,
                width: future ? 1 : 1.5,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (view == 0)
            SizedBox(
              width: double.infinity,
              height: 21,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: dayLabel,
              ),
            )
          else
            dayLabel,
          if ((hasDeleted ? remainingCents > 0 : dayAmount != null) && (view == 1 || date.day == 5 || closing)) ...[
            SizedBox(height: closing ? 1 : 2),
            SizedBox(
              height: closing ? 14 : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  hasDeleted ? formatHomeMoney(remainingCents) : '\$$dayAmount',
                  maxLines: 1,
                  style: AppTypography.caption.copyWith(
                    color: today
                        ? AppTokens.textInverse
                        : AppTokens.textPrimary,

                    height: closing ? 1.17 : 1.4,
                  ),
                ),
              ),
            ),
            if (closing && view == 1) ...[
              const SizedBox(height: 1),
              // 마감일의 세 줄을 60px 안에 맞추되 실제 글자 스타일은 유지한다.
              SizedBox(
                height: 14,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '+2.4k',
                    style: AppTypography.caption.copyWith(
                      color: AppTokens.textPrimary,

                      height: 1.17,
                    ),
                  ),
                ),
              ),
            ],
          ],
          if (visibleDots.isNotEmpty) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < visibleDots.length; index++) ...[
                  if (index > 0) const SizedBox(width: 3),
                  Container(
                    key: Key('home-day-${date.day}-dot-$index'),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: visibleDots[index],
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Simple은 마감일 설명만, Detail은 카드·급여·마감일·오늘 범례를 표시한다.
  Widget legend() {
    if (liveState != null) return _liveLegend();
    if (view == 0) {
      if (card != 0 && HomePreviewData.closingDays[card] == null) {
        return const SizedBox.shrink();
      }
      final closingColor = card == 0
          ? AppPalette.accentSky
          : HomePreviewData.cardColors[card];
      return Padding(
        padding: const EdgeInsets.only(left: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: const Key('home-simple-closing-marker'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border.all(color: closingColor, width: 1.5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                'Closing date (cycle total, in card color)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final visibleCards = card == 0 ? [1, 2, 3, 4] : [card];
    final closingColors = [
      for (final card in visibleCards)
        if (HomePreviewData.closingDays[card] != null)
          HomePreviewData.cardColors[card],
    ];
    final labelStyle = AppTypography.caption.copyWith(
      color: AppTokens.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            key: const Key('home-legend-methods'),
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (
                  var position = 0;
                  position < visibleCards.length;
                  position++
                ) ...[
                  if (position > 0) const SizedBox(width: AppSpacing.md),
                  _legendItem(
                    visibleCards[position] == 4
                        ? 'Debit'
                        : HomePreviewData.cardNames[visibleCards[position]],
                    HomePreviewData.cardColors[visibleCards[position]],
                  ),
                ],
                const SizedBox(width: AppSpacing.md),
                _legendItem('Payday', AppTokens.brandLime),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (closingColors.isNotEmpty) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var index = 0;
                      index < closingColors.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: 2),
                      Container(
                        key: Key('home-closing-marker-$index'),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          border: Border.all(
                            color: closingColors[index],
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                    const SizedBox(width: 5),
                    Text('Closing day', style: labelStyle),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Container(
                key: const Key('home-today-marker'),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppTokens.brandPurple,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 5),
              Text('Today', style: labelStyle),
            ],
          ),
        ],
      ),
    );
  }

  /// 실제 선택된 결제수단과 서버에서 제공한 마감일 범례를 표시한다.
  Widget _liveLegend() {
    final state = liveState!;
    final methods = state.selectedCardId == null ? state.paymentMethods : state.paymentMethods.where((method) => method.id == state.selectedCardId).toList();
    final closing = methods.where((method) => method.isCredit).toList();
    if (view == 0) {
      if (closing.isEmpty) return const SizedBox.shrink();
      return Row(children: [Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: Border.all(color: _methodColor(closing.first.color), width: 1.5))), const SizedBox(width: 5), Flexible(child: Text('Closing day', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary), overflow: TextOverflow.ellipsis))]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final method in methods) ...[_legendItem(method.name, _methodColor(method.color)), const SizedBox(width: AppSpacing.md)],
        if (state.period?.mode == 'all' && state.days.values.any((day) => day.income.any((income) => income.incomeType == 'paycheck'))) _legendItem('Payday', AppTokens.brandLime),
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
