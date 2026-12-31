// KO: 캐러셀 첫 장인 All cards의 이번 달·지난달 비교와 명세서 요약이 없는 카드의 기본 정보를 표시한다. | EN: Shows month-over-month spending on the All cards carousel page and fallback information when a card has no statement summary.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_carousel_card.dart';

/// 전체 월간 비교 또는 명세서 요약이 없는 카드의 기본 정보를 표시한다.
class DashboardMonthCard extends StatelessWidget {
  const DashboardMonthCard({
    super.key,
    required this.name,
    required this.color,
    required this.totalCents,
    this.comparison,
    this.periodLabel,
  });

  final String name;
  final Color color;
  final int totalCents;
  final DashboardMonthComparison? comparison;
  final String? periodLabel;

  @override
  Widget build(BuildContext context) {
    final pace = comparison;
    final current = pace?.current.cents ?? 0;
    final previous = pace?.previous.cents ?? 0;
    final limit = current.abs() > previous.abs()
        ? current.abs()
        : previous.abs();
    final delta = current - previous;
    final comparisonText = delta == 0
        ? 'Same spending as last month'
        : '${formatHomeMoney(delta.abs())} ${delta < 0 ? 'less' : 'more'} than last month';
    return DashboardCarouselCard(
      name: name,
      color: color,
      totalCents: totalCents,
      daysLeft: pace?.monthEnd.difference(pace.current.end).inDays,
      description: pace == null ? periodLabel : comparisonText,
      headerSpacing: pace == null ? AppSpacing.xs : AppSpacing.sm,
      descriptionColor: pace == null
          ? AppTokens.textSecondary
          : AppTokens.brandPurple,
      footer: pace == null
          ? null
          : Column(
              spacing: AppSpacing.sm,
              children: [
                _ComparisonBar(
                  period: pace.current,
                  limit: limit,
                  color: color,
                ),
                _ComparisonBar(
                  period: pace.previous,
                  limit: limit,
                  color: AppTokens.borderStrong,
                ),
              ],
            ),
    );
  }
}

/// 두 달의 비교 막대는 같은 기준 금액으로 너비를 표시한다.
class _ComparisonBar extends StatelessWidget {
  const _ComparisonBar({
    required this.period,
    required this.limit,
    required this.color,
  });

  final DashboardSpendingPeriod period;
  final int limit;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.xs,
    children: [
      DashboardCardLabelRow(
        gap: AppSpacing.xs,
        leading: Text(
          '${homeMonths[period.start.month - 1]} ${period.start.day}–${period.end.day}',
          style: AppTypography.caption.copyWith(color: AppTokens.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          formatHomeMoney(period.cents),
          textAlign: TextAlign.end,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodyMediumStrong,
        ),
      ),
      SizedBox(
        height: 6,
        width: double.infinity,
        child: DecoratedBox(
          decoration: const ShapeDecoration(
            color: AppTokens.surface,
            shape: StadiumBorder(),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: limit == 0 ? 0 : period.cents.abs() / limit,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: color,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
