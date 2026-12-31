// KO: All cards 하단의 Income vs. spending에서 수입·지출·순금액과 로딩·재시도 상태를 표시한다. | EN: Shows income, spending, and net totals, along with loading and retry states, in the All cards cash-flow section.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';
import '../../models/dashboard_models.dart';
import '../dashboard_motion.dart';
import 'dashboard_card.dart';

part 'dashboard_cash_flow_chart.dart';

class DashboardCashFlowCard extends StatelessWidget {
  const DashboardCashFlowCard({
    super.key,
    required this.receivedIncome,
    required this.onRetryCashFlow,
    required this.month,
    required this.today,
    required this.yearly,
    required this.loadYear,
    required this.onSelectMonth,
  });

  final Future<Map<DateTime, int>?> receivedIncome;
  final VoidCallback onRetryCashFlow;
  final DateTime month;
  final DateTime today;
  final List<DashboardBucket> yearly;
  final Future<List<DashboardBucket>> Function(int year, bool retry)? loadYear;
  final ValueChanged<DateTime>? onSelectMonth;

  /// 수입 조회 상태에 따라 현금 흐름 카드 또는 재시도 버튼을 표시한다.
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<DateTime, int>?>(
    future: receivedIncome,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const DashboardCard(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final income = snapshot.data;
      if (income == null) {
        return DashboardCard(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Cash flow unavailable',
                  style: AppTypography.bodyMedium,
                ),
              ),
              TextButton(
                onPressed: onRetryCashFlow,
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      }
      return _CashFlowCard(
        month: month,
        today: today,
        income: income,
        yearly: yearly,
        loadYear: loadYear,
        onSelectMonth: onSelectMonth,
      );
    },
  );
}

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.month, required this.today, required this.income, required this.yearly, required this.loadYear, required this.onSelectMonth});

  final DateTime month;
  final DateTime today;
  final Map<DateTime, int> income;
  final List<DashboardBucket> yearly;
  final Future<List<DashboardBucket>> Function(int year, bool retry)? loadYear;
  final ValueChanged<DateTime>? onSelectMonth;

  /// 수입과 지출은 확정된 월까지만 표시한다.
  bool _isFuture(DateTime date) => date.isAfter(DateTime.utc(today.year, today.month));

  /// 선택한 월의 수입, 지출, 순금액을 함께 갱신한다.
  Widget _totals() {
    final futureMonth = _isFuture(month);
    final received = futureMonth ? 0 : income[month] ?? 0;
    final spending = futureMonth
        ? 0
        : yearly.where((bucket) => bucket.date == month).firstOrNull?.cents ?? 0;
    final maxTotal = math.max(received.abs(), spending.abs());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text('Income − Spending', style: dashboardCaption),
            Text(
              _signedMoney(received - spending),
              style: AppTypography.heading1.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        Column(
          spacing: AppSpacing.sm,
          children: [
            _CashBar(label: 'Income', cents: received, limit: maxTotal, color: AppTokens.brandLime, marker: 'income_dot.svg'),
            _CashBar(label: 'Spending', cents: -spending, limit: maxTotal, color: AppTokens.brandPurple, marker: 'spending_dot.svg'),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _totals(),
          const Divider(height: 1, color: AppTokens.borderSubtle),
          _CashFlowChart(
            month: month,
            today: today,
            income: income,
            yearly: yearly,
            loadYear: loadYear,
            onSelectMonth: onSelectMonth,
          ),
        ],
      ),
    );
  }
}

class _CashBar extends StatelessWidget {
  const _CashBar({
    required this.label,
    required this.cents,
    required this.limit,
    required this.color,
    required this.marker,
  });

  final String label;
  final int cents;
  final int limit;
  final Color color;
  final String marker;

  @override
  Widget build(BuildContext context) => Column(
    spacing: AppSpacing.sm,
    children: [
      Row(
        children: [
          SvgPicture.asset('assets/dashboard/$marker'),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(label, style: dashboardCaption)),
          Text(_signedMoney(cents), style: AppTypography.caption),
        ],
      ),
      ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: ColoredBox(
          color: AppTokens.surface,
          child: Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: limit == 0 ? 0 : cents.abs() / limit,
                end: limit == 0 ? 0 : cents.abs() / limit,
              ),
              duration: dashboardDuration(context, dashboardCashFlowDuration),
              curve: dashboardEaseInOut,
              builder: (_, fraction, child) =>
                  FractionallySizedBox(widthFactor: fraction, child: child),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: const SizedBox(height: 10),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

String _signedMoney(int cents) => cents > 0
    ? '+${formatHomeMoney(cents)}'
    : cents < 0
    ? '−${formatHomeMoney(cents.abs())}'
    : formatHomeMoney(0);
