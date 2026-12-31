// KO: 캐러셀의 개별 결제수단 카드를 조립한다. 신용카드는 명세서 사이클, Cash·Debit은 달력 월 기준으로 표시한다. | EN: Builds individual carousel cards using the statement cycle for credit cards and the calendar month for Cash and Debit.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../home/home_format.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_card_timeline.dart';
import 'dashboard_carousel_card.dart';

class DashboardStatementCard extends StatelessWidget {
  const DashboardStatementCard({
    super.key,
    required this.statement,
  });

  final DashboardStatement statement;

  @override
  Widget build(BuildContext context) {
    final daysLeft = statement.end.difference(statement.spentThrough).inDays;
    return DashboardCarouselCard(
      name: statement.name,
      color: statement.color,
      totalCents: statement.totalCents,
      daysLeft: daysLeft,
      description:
          'Statement so far · Cycle ${formatDashboardShortDate(statement.start)} – ${formatDashboardShortDate(statement.end)}',
      footer: DashboardCardTimeline(
        start: statement.start,
        end: statement.end,
        spentThrough: statement.spentThrough,
        color: AppPalette.accentSky,
      ),
    );
  }
}

/// 마감일이 없는 결제수단은 이번 달 전체를 타임라인에 표시한다.
class DashboardMonthlyPaymentCard extends StatelessWidget {
  const DashboardMonthlyPaymentCard({
    super.key,
    required this.name,
    required this.color,
    required this.totalCents,
    required this.today,
  });

  final String name;
  final Color color;
  final int totalCents;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final start = DateTime.utc(today.year, today.month);
    final end = DateTime.utc(today.year, today.month + 1, 0);
    final spentThrough = DateTime.utc(today.year, today.month, today.day);
    return DashboardCarouselCard(
      name: name,
      color: color,
      totalCents: totalCents,
      daysLeft: end.difference(spentThrough).inDays,
      lastDayLabel: 'Month ends today',
      description:
          'Spent this month · ${homeMonths[start.month - 1]} ${start.day} – ${end.day}',
      footer: DashboardCardTimeline(
        start: start,
        end: end,
        spentThrough: spentThrough,
        color: color,
      ),
    );
  }
}
