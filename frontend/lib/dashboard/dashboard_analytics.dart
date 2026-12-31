// KO: 대시보드 하단에서 분석 카드를 배치한다. Spending과 Category breakdown은 항상, By card와 Income vs. spending은 All cards에서 표시한다. | EN: Assembles the Dashboard analytics cards. Spending and Category breakdown appear for every selection, while By card and Income vs. spending appear under All cards.

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/dashboard_models.dart';
import 'widgets/dashboard_breakdown_card.dart';
import 'widgets/dashboard_cash_flow_card.dart';
import 'widgets/dashboard_spending_card.dart';

class DashboardAnalytics extends StatelessWidget {
  const DashboardAnalytics({
    super.key,
    required this.summary,
    required this.receivedIncome,
    required this.onRetryCashFlow,
    required this.showAll,
    this.isCycle = false,
    required this.month,
    required this.today,
    this.onSelectMonth,
    this.loadSpendingYear,
  });

  final DashboardSummary summary;
  final Future<Map<DateTime, int>?> receivedIncome;
  final VoidCallback onRetryCashFlow;
  final bool showAll;
  final bool isCycle;
  final DateTime month;
  final DateTime today;
  final ValueChanged<DateTime>? onSelectMonth;
  final Future<List<DashboardBucket>> Function(int year, bool retry)? loadSpendingYear;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      Material(
        type: MaterialType.transparency,
        child: DashboardSpendingCard(
          key: const Key('dashboard-spending-card'),
          daily: summary.daily,
          isCycle: isCycle,
          today: today,
        ),
      ),
      if (showAll) DashboardBreakdownCard(title: 'By card', rows: summary.paymentMethods),
      DashboardBreakdownCard(title: 'Category breakdown', rows: summary.categories),
      if (showAll) ...[
        Text('Income vs. spending', style: AppTypography.heading2),
        DashboardCashFlowCard(
          receivedIncome: receivedIncome,
          onRetryCashFlow: onRetryCashFlow,
          month: month,
          today: today,
          yearly: summary.yearly,
          loadYear: loadSpendingYear,
          onSelectMonth: onSelectMonth,
        ),
      ],
    ],
  );
}
