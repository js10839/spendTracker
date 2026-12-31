// KO: 카드 마감일 선택을 위한 1–31일 그리드, 선택 셀, 오늘 범례를 제공한다. | EN: Provides the 1–31 day grid, selection tiles, and Today legend used for card closing dates.

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

/// 월별 마감일과 매월 말일을 선택한다. 31일은 짧은 달에 말일로 처리한다.
class AppClosingDayPicker extends StatelessWidget {
  const AppClosingDayPicker({
    super.key,
    required this.selectedDay,
    required this.onSelected,
    required this.today,
  });

  final int? selectedDay;
  final ValueChanged<int?> onSelected;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AppDaySelectionGrid(
        itemCount: 31,
        itemBuilder: (context, index) => _day(index + 1),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: AppTokens.brandLime, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: AppSpacing.sm),
        Text('Closing date', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary)),
        const SizedBox(width: AppSpacing.lg),
        Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: Border.all(color: AppTokens.brandPurple, width: 1.5))),
        const SizedBox(width: AppSpacing.sm),
        Text('Today', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary)),
      ]),
      const SizedBox(height: 14),
      Material(
        color: AppTokens.background,
        shape: StadiumBorder(side: BorderSide(color: AppTokens.borderSubtle)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          onTap: () => onSelected(31),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              'Last day of month',
              style: AppTypography.caption.copyWith(color: AppTokens.textBody),
            ),
          ),
        ),
      ),
    ],
  );

  /// 날짜를 선택하고 오늘은 보라색 테두리로 표시한다.
  Widget _day(int day) {
    final selected = selectedDay == day;
    return AppDaySelectionTile(
      key: ValueKey('closing-day-$day'),
      label: '$day',
      selected: selected,
      today: today.day == day,
      closingStyle: true,
      onTap: selectedDay != null && !selected
          ? null
          : () => onSelected(selected ? null : day),
    );
  }
}

/// 날짜와 요일을 7열에 동일한 간격으로 배치한다.
class AppDaySelectionGrid extends StatelessWidget {
  const AppDaySelectionGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.emptyHeight = 49,
    this.spacing = AppSpacing.xs,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double emptyHeight;
  final double spacing;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < (itemCount + 6) ~/ 7; row++) ...[
        if (row > 0) SizedBox(height: spacing),
        Row(
          children: [
            for (var column = 0; column < 7; column++) ...[
              if (column > 0) SizedBox(width: spacing),
              Expanded(
                child: row * 7 + column < itemCount
                    ? itemBuilder(context, row * 7 + column)
                    : SizedBox(height: emptyHeight),
              ),
            ],
          ],
        ),
      ],
    ],
  );
}

/// 날짜와 요일 선택에서 동일한 크기와 오늘 표시를 사용한다.
class AppDaySelectionTile extends StatelessWidget {
  const AppDaySelectionTile({
    super.key,
    required this.label,
    required this.selected,
    required this.today,
    required this.onTap,
    this.muted = false,
    this.centered = false,
    this.closingStyle = false,
    this.circular = false,
    this.semanticLabel,
  });

  final String label;
  final bool selected;
  final bool today;
  final bool muted;
  final bool centered;
  final bool closingStyle;
  final bool circular;
  final String? semanticLabel;
  final VoidCallback? onTap;

  @override
  /// 요일의 원형 타일은 좁은 화면에서도 칸 너비 안에 맞춘다.
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(circular ? AppRadius.full : AppRadius.md);
    final content = circular
        ? AspectRatio(
            aspectRatio: 1,
            child: Center(child: Text(label, semanticsLabel: semanticLabel, style: AppTypography.bodyLargeStrong.copyWith(height: 1.30, color: selected ? AppTokens.textInverse : AppTokens.textPrimary))),
          )
        : Container(
            height: 49,
            padding: closingStyle ? const EdgeInsets.all(8) : EdgeInsets.only(top: 6, bottom: centered ? 5 : 0),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: today ? Border.all(color: closingStyle ? AppTokens.brandPurple : AppTokens.brandPurple.withValues(alpha: 114 / 255), width: 1.5) : null,
            ),
            alignment: closingStyle ? Alignment.topLeft : centered ? Alignment.center : Alignment.topCenter,
            child: Text(
              label,
              style: AppTypography.bodyMedium.copyWith(
                fontWeight: closingStyle && selected ? FontWeight.w600 : null,
                color: closingStyle ? AppTokens.textPrimary : selected
                    ? AppTokens.textInverse
                    : today
                    ? AppTokens.textAccent
                    : muted
                    ? AppTokens.textDisabled
                    : AppTokens.textPrimary,
              ),
            ),
          );
    final tile = Material(
      color: selected ? (closingStyle ? AppTokens.brandLime : AppTokens.brandPurple) : AppTokens.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        onTap: onTap,
        child: content,
      ),
    );
    return circular
        ? Semantics(selected: selected, button: true, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 44), child: tile)))
        : tile;
  }
}

/// 오늘 날짜 테두리의 의미를 설명한다.
class AppTodayLegend extends StatelessWidget {
  const AppTodayLegend({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppTokens.brandPurple.withValues(alpha: 114 / 255),
            width: 1.5,
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        'Today',
        style: AppTypography.caption.copyWith(color: AppTokens.textSecondary),
      ),
    ],
  );
}
