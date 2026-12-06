import 'dart:ui' show Color;

import '../calendar/calendar_dates.dart';
import 'dashboard_color.dart';

class DashboardStatement {
  const DashboardStatement({
    required this.name,
    required this.color,
    required this.totalCents,
    required this.start,
    required this.end,
    required this.spentThrough,
    this.topCategories = const [],
  });

  factory DashboardStatement.fromJson(Map<String, dynamic> json) {
    final hex = json['color'] as String;
    return DashboardStatement(
      name: json['name'] as String,
      color: parseDashboardColor(hex),
      totalCents: json['total_cents'] as int,
      start: parseCalendarDate(json['start_date'] as String),
      end: parseCalendarDate(json['end_date'] as String),
      spentThrough: parseCalendarDate(json['spent_through'] as String),
      topCategories: [
        for (final entry in json['top_categories'] as List<dynamic>)
          (
            name: entry['name'] as String,
            amountCents: entry['amount_cents'] as int,
          ),
      ],
    );
  }

  final String name;
  final Color color;
  final int totalCents;
  final DateTime start;
  final DateTime end;
  final DateTime spentThrough;
  final List<({String name, int amountCents})> topCategories;
}

class DashboardSummary {
  const DashboardSummary({
    required this.monthlySpendingCents,
    required this.rollingSpendingCents,
    required this.statements,
    required this.daily,
    required this.yearly,
    required this.paymentMethods,
    required this.categories,
  });

  /// 결제수단과 거래가 없는 대시보드의 기본 집계다.
  const DashboardSummary.empty() : monthlySpendingCents = 0, rollingSpendingCents = 0, statements = const [], daily = const [], yearly = const [], paymentMethods = const [], categories = const [];

  final int monthlySpendingCents;
  final int rollingSpendingCents;
  final List<DashboardStatement> statements;
  final List<DashboardBucket> daily;
  final List<DashboardBucket> yearly;
  final List<DashboardAmount> paymentMethods;
  final List<DashboardAmount> categories;
}

typedef DashboardAmount = ({String name, int cents, Color color});

class DashboardBucket {
  const DashboardBucket({
    required this.date,
    required this.cents,
    this.paymentMethods = const {},
  });

  final DateTime date;
  final int cents;
  final Map<String, DashboardAmount> paymentMethods;
}
