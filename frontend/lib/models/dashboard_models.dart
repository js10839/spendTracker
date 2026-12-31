// KO: 대시보드 상단의 카드 명세서·월간 비교와 하단 차트에 전달하는 집계 데이터 타입을 정의한다. | EN: Defines statement, monthly comparison, and aggregate data models shared by Dashboard headers and charts.

import 'dart:ui' show Color;

import '../core/date_only.dart';
import 'calendar_models.dart';
import '../dashboard/dashboard_color.dart';

class DashboardStatement {
  const DashboardStatement({
    required this.paymentMethodId,
    required this.name,
    required this.color,
    required this.totalCents,
    required this.start,
    required this.end,
    required this.spentThrough,
  });

  factory DashboardStatement.fromJson(Map<String, dynamic> json) {
    final hex = json['color'] as String;
    return DashboardStatement(
      paymentMethodId: json['payment_method_id'] as String,
      name: json['name'] as String,
      color: parseDashboardColor(hex),
      totalCents: json['total_cents'] as int,
      start: parseCalendarDate(json['start_date'] as String),
      end: parseCalendarDate(json['end_date'] as String),
      spentThrough: parseCalendarDate(json['spent_through'] as String),
    );
  }

  final String paymentMethodId;
  final String name;
  final Color color;
  final int totalCents;
  final DateTime start;
  final DateTime end;
  final DateTime spentThrough;
}

class DashboardSummary {
  const DashboardSummary({
    required this.monthlySpendingCents,
    required this.statements,
    required this.daily,
    required this.yearly,
    required this.paymentMethods,
    required this.categories,
    this.paymentMethodTotals = const {},
    this.monthComparison,
  });

  /// 결제수단과 거래가 없는 대시보드의 기본 집계다.
  const DashboardSummary.empty()
    : monthlySpendingCents = 0,
      statements = const [],
      daily = const [],
      yearly = const [],
      paymentMethods = const [],
      categories = const [],
      paymentMethodTotals = const {},
      monthComparison = null;

  final int monthlySpendingCents;
  final List<DashboardStatement> statements;
  final List<DashboardBucket> daily;
  final List<DashboardBucket> yearly;
  final List<DashboardAmount> paymentMethods;
  final List<DashboardAmount> categories;
  final Map<String, int> paymentMethodTotals;
  final DashboardMonthComparison? monthComparison;
}

typedef DashboardSpendingPeriod = ({DateTime start, DateTime end, int cents});

class DashboardMonthComparison {
  const DashboardMonthComparison({
    required this.current,
    required this.previous,
    required this.monthEnd,
  });

  /// 서버가 계산한 이번 달과 지난달의 같은 경과 일수를 읽는다.
  factory DashboardMonthComparison.fromJson(Map<String, dynamic> json) =>
      DashboardMonthComparison(
        current: _period(json['current'] as Map<String, dynamic>),
        previous: _period(json['previous'] as Map<String, dynamic>),
        monthEnd: parseCalendarDate(json['current_cycle_end'] as String),
      );

  final DashboardSpendingPeriod current;
  final DashboardSpendingPeriod previous;
  final DateTime monthEnd;

  /// 비교 범위와 합계를 날짜 전용 값으로 변환한다.
  static DashboardSpendingPeriod _period(Map<String, dynamic> period) => (
    start: parseCalendarDate(period['start_date'] as String),
    end: parseCalendarDate(period['end_date'] as String),
    cents: period['total_cents'] as int,
  );
}

typedef DashboardCycle = ({
  CalendarWindow window,
  DateTime previousAnchor,
  DateTime nextAnchor,
});

typedef DashboardPaymentPeriod = ({
  DashboardSummary summary,
  DashboardCycle? cycle,
});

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
