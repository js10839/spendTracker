// KO: 대시보드 하단의 최초 로딩에서 Spending과 All cards의 By card 자리를 스켈레톤으로 표시한다. | EN: Shows initial-loading skeletons for the Spending card and, under All cards, the By card section.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import 'dashboard_breakdown_card.dart';
import 'dashboard_card.dart';
import 'dashboard_spending_card.dart';
import 'dashboard_spending_chart.dart';

/// 첫 화면에 들어오는 두 분석 카드의 여백과 높이를 실제 카드와 맞춘다.
class DashboardAnalyticsSkeleton extends StatelessWidget {
  const DashboardAnalyticsSkeleton({super.key, this.showByCard = true});

  final bool showByCard;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading dashboard',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        const DashboardCard(
          key: Key('dashboard-spending-skeleton'),
          color: AppTokens.surface,
          horizontalPadding: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              Visibility(
                visible: false,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: DashboardSpendingCardHeader(),
              ),
              SizedBox(height: DashboardSpendingChart.heightWithLabels),
            ],
          ),
        ),
        if (showByCard) DashboardCard(
          key: const Key('dashboard-by-card-skeleton'),
          color: AppTokens.surface,
          child: Column(
            spacing: AppSpacing.sm,
            children: [
              ExcludeSemantics(child: Text(' ', style: AppTypography.heading3)),
              const SizedBox(height: DashboardBreakdownCard.chartSize),
            ],
          ),
        ),
      ],
    ),
  );
}
