// KO: 대시보드 하단의 Spending 카드 제목, 날짜 선택 상태, 지출이 없는 경우의 표시를 관리한다. | EN: Manages the Spending card header, selected day, and empty state, and passes data to the chart.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_card.dart';
import 'dashboard_spending_chart.dart';
import 'dashboard_spending_chart_data.dart' show rankDashboardPaymentMethods;

class DashboardSpendingCard extends StatefulWidget {
  const DashboardSpendingCard({
    super.key,
    required this.daily,
    required this.isCycle,
    required this.today,
  });

  final List<DashboardBucket> daily;
  final bool isCycle;
  final DateTime today;

  @override
  State<DashboardSpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends State<DashboardSpendingCard> {
  DateTime? _selectedDate;
  bool _userSelected = false;

  @override
  void didUpdateWidget(covariant DashboardSpendingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.daily.firstOrNull?.date == oldWidget.daily.firstOrNull?.date) return;
    _selectedDate = null;
    _userSelected = false;
  }

  @override
  Widget build(BuildContext context) {
    final buckets = widget.daily;
    final hasSpending = buckets.any(
      (bucket) => bucket.cents != 0 || bucket.paymentMethods.values.any((row) => row.cents != 0),
    );
    final selected = _userSelected
        ? buckets.indexWhere((bucket) => bucket.date == _selectedDate)
        : buckets.indexWhere((bucket) => bucket.date == widget.today && bucket.cents != 0);
    return DashboardCard(
      horizontalPadding: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          const DashboardSpendingCardHeader(),
          if (hasSpending)
            DashboardSpendingChart(
              buckets: buckets,
              isCycle: widget.isCycle,
              today: widget.today,
              methodOrder: rankDashboardPaymentMethods(buckets),
              selected: selected < 0 ? null : selected,
              onSelected: (index) => setState(() {
                _userSelected = true;
                _selectedDate = index == selected ? null : buckets[index].date;
              }),
            )
          else
            const SizedBox(
              height: DashboardSpendingChart.heightWithLabels,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.twoXL),
                child: _EmptySpendingLabel(),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptySpendingLabel extends StatelessWidget {
  const _EmptySpendingLabel();

  @override
  Widget build(BuildContext context) => Text('No spending for this period', style: dashboardCaption);
}

class DashboardSpendingCardHeader extends StatelessWidget {
  const DashboardSpendingCardHeader({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
    child: Row(
      children: [
        Expanded(child: DashboardDetailsButton(title: 'Spending', labelStyle: AppTypography.heading3)),
        const DashboardDetailsButton(title: 'Spending'),
      ],
    ),
  );
}
