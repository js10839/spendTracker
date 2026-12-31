// KO: Spending 차트가 그릴 결제수단별 막대 순서·높이와 지출·환불 금액 축을 계산한다. | EN: Prepares payment-method ordering, stacked bar heights, and an axis that accounts for both spending and refunds.

import 'dart:math' as math;
import 'dart:ui' show Color;

import '../../models/dashboard_models.dart';

typedef DashboardSpendingChartData = ({
  List<List<DashboardAmount>> bars,
  int axisTop,
  int axisSpan,
  List<int> axisMarks,
});

/// 날짜별 막대와 지출·환불을 함께 그릴 금액 축을 계산한다.
DashboardSpendingChartData buildDashboardSpendingChartData(
  List<DashboardBucket> buckets, {
  required List<String> methodOrder,
  required Color fallbackColor,
}) {
  final bars = [
    for (final bucket in buckets)
      bucket.paymentMethods.isNotEmpty
          ? _orderedPaymentMethods(bucket, methodOrder).toList()
          : [(name: '', cents: bucket.cents, color: fallbackColor)],
  ];
  var highest = 0;
  var lowest = 0;
  for (final bar in bars) {
    highest = math.max(highest, positiveSpendingCents(bar));
    lowest = math.min(
      lowest,
      bar.fold(0, (sum, row) => sum + math.min(0, row.cents)),
    );
  }
  final refund = -lowest;
  final step = _axisStep((math.max(highest, refund) + 1) ~/ 2);
  final high = highest == 0 && refund > 0
      ? 0
      : (refund <= highest ? 2 : (highest + step - 1) ~/ step) * step;
  // 소액 환불은 양수와 같은 축에 표시하고, 이때 음수 눈금은 생략한다.
  final refundExtent = refund == 0
      ? 0
      : highest > 0 && refund < step
      ? _axisStep(refund)
      : ((refund + step - 1) ~/ step) * step;
  final span = high + refundExtent;
  final lowestTick = highest > 0 && refund < step ? 0 : -refundExtent;
  final marks = [for (var mark = high; mark >= lowestTick; mark -= step) mark];
  return (bars: bars, axisTop: high, axisSpan: span, axisMarks: marks);
}

/// 날짜 범위의 순지출을 기준으로 막대마다 결제수단을 같은 순서로 쌓는다.
List<String> rankDashboardPaymentMethods(List<DashboardBucket> buckets) {
  final ranked = _sumPaymentMethods(buckets).entries.toList()
    ..sort((a, b) {
      final byAmount = b.value.cents.compareTo(a.value.cents);
      if (byAmount != 0) return byAmount;
      final byName = a.value.name.compareTo(b.value.name);
      return byName == 0 ? a.key.compareTo(b.key) : byName;
    });
  return [for (final method in ranked) method.key];
}

/// 각 날짜 막대에서 해당 결제수단의 합계를 공통 순서로 반환한다.
Iterable<DashboardAmount> _orderedPaymentMethods(
  DashboardBucket bucket,
  List<String> methodOrder,
) sync* {
  for (final id in methodOrder) {
    final method = bucket.paymentMethods[id];
    if (method != null && method.cents != 0) yield method;
  }
}

/// 결제수단별 순지출을 합산해 날짜 범위의 막대 순서를 정할 때 사용한다.
Map<String, DashboardAmount> _sumPaymentMethods(
  Iterable<DashboardBucket> buckets,
) {
  final methods = <String, DashboardAmount>{};
  for (final bucket in buckets) {
    for (final MapEntry(key: id, value: method)
        in bucket.paymentMethods.entries) {
      methods[id] = (
        name: method.name,
        color: method.color,
        cents: (methods[id]?.cents ?? 0) + method.cents,
      );
    }
  }
  return methods;
}

/// 환불을 제외하고 0축 위에 쌓일 합계를 계산한다.
int positiveSpendingCents(Iterable<DashboardAmount> bar) =>
    bar.fold(0, (sum, row) => sum + math.max(0, row.cents));

/// 자릿수마다 읽기 쉬운 금액 단위로 공통 눈금 간격을 정한다.
int _axisStep(int minimum) {
  var unit = 1;
  while (minimum > 10 * unit) {
    unit *= 10;
  }
  return [
    unit,
    2 * unit,
    if (unit > 1) 5 * unit ~/ 2,
    5 * unit,
    10 * unit,
  ].firstWhere((step) => step >= minimum);
}
