import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/models/dashboard_models.dart';
import 'package:spending_tracker/data/dashboard/dashboard_repository.dart';

import 'package:spending_tracker/calendar/calendar_dates.dart';
import 'package:spending_tracker/models/payment_method.dart';

import 'home_fixtures.dart';

typedef DashboardFixtureTransaction = ({
  DateTime date,
  int card,
  String merchant,
  int cents,
});

/// Local monthly-chart samples, independent of Supabase, login, and the API.
///
/// 월별 막대와 결제수단의 합계가 일치하는지 고정 거래로 검증한다.
abstract final class DashboardFixtureData {
  static final asOf = DateTime(2026, 8, 31);
  static final month = DateTime(2026, 8);

  // Stable sample UUIDs for Chase, Amex, Cash and BofA, respectively.
  static const paymentMethodIds = [
    '00000000-0000-4000-8000-000000000001',
    '00000000-0000-4000-8000-000000000002',
    '00000000-0000-4000-8000-000000000003',
    '00000000-0000-4000-8000-000000000004',
  ];

  static const _purchases = <({String merchant, int cents})>[
    (merchant: 'Blue Bottle Coffee', cents: 575),
    (merchant: 'Trader Joe’s', cents: 6842),
    (merchant: 'Sweetgreen', cents: 1845),
    (merchant: 'Shell', cents: 5290),
    (merchant: 'Target', cents: 4236),
    (merchant: 'Local bakery', cents: 925),
    (merchant: 'Costco', cents: 14872),
    (merchant: 'Metro fare', cents: 300),
    (merchant: 'Neighborhood restaurant', cents: 3875),
    (merchant: 'Pharmacy', cents: 2139),
  ];

  /// Deterministic purchases: 2–4 per active day and two empty days.
  static final transactions = List<DashboardFixtureTransaction>.unmodifiable([
    for (var day = 1; day <= 31; day++)
      if (day != 7 && day != 21)
        for (var purchase = 0; purchase < 2 + day % 3; purchase++)
          (
            date: DateTime(2026, 8, day),
            card: 1 + (day + purchase) % 4,
            merchant:
                _purchases[(day + purchase * 3) % _purchases.length].merchant,
            cents:
                _purchases[(day + purchase * 3) % _purchases.length].cents +
                (day % 5) * 100,
          ),
  ]);

  /// Same shape as the dashboard response's monthly_spending section.
  /// Amounts are integer cents. Fresh maps allow independent preview consumers.
  static Map<String, Object?> get monthlySpending => {
    'start_date': '2026-08-01',
    'end_date': '2026-08-31',
    'buckets': [for (var day = 1; day <= 31; day++) _bucket(day)],
  };

  static Map<String, Object?> _bucket(int day) {
    final totals = <int, int>{};
    for (final transaction in transactions) {
      if (transaction.date.day == day) {
        totals.update(
          transaction.card,
          (cents) => cents + transaction.cents,
          ifAbsent: () => transaction.cents,
        );
      }
    }
    final cards = totals.keys.toList()
      ..sort(
        (a, b) => HomeFixtureData.cardNames[a].compareTo(
          HomeFixtureData.cardNames[b],
        ),
      );
    return {
      'date': '2026-08-${day.toString().padLeft(2, '0')}',
      'total_cents': totals.values.fold<int>(0, (sum, cents) => sum + cents),
      'payment_methods': [
        for (final card in cards)
          {
            'payment_method_id': paymentMethodIds[card - 1],
            'name': HomeFixtureData.cardNames[card],
            'color':
                '#${HomeFixtureData.cardColors[card].toARGB32().toRadixString(16).substring(2).toUpperCase()}',
            'total_cents': totals[card]!,
          },
      ],
    };
  }
}

final dashboardFixtureToday = DateTime.utc(2026, 8, 24);

Iterable<DashboardFixtureTransaction> _fixturePurchases(DateTime month) sync* {
  final total = month.year == 2026 ? _guestSpending[month.month] : null;
  if (total == null) return;

  final lastDay = month.month == 8
      ? 24
      : DateTime.utc(month.year, month.month + 1, 0).day;
  final entries = DashboardFixtureData.transactions
      .where((entry) => entry.date.day <= lastDay)
      .toList();
  final weight = entries.fold<int>(0, (sum, entry) => sum + entry.cents);
  var cumulativeWeight = 0;
  var allocated = 0;
  // Scale the shared sample purchases without losing cents.
  for (final entry in entries) {
    cumulativeWeight += entry.cents;
    final next = cumulativeWeight * total ~/ weight;
    yield (
      date: DateTime.utc(month.year, month.month, entry.date.day),
      card: entry.card,
      merchant: entry.merchant,
      cents: next - allocated,
    );
    allocated = next;
  }
}

DashboardBucket _guestBucket(DateTime date, Map<int, int> totals) =>
    DashboardBucket(
      date: date,
      cents: totals.values.fold(0, (sum, cents) => sum + cents),
      paymentMethods: {
        for (final (index, id) in DashboardFixtureData.paymentMethodIds.indexed)
          if (totals[index + 1] case final cents?)
            id: (
              name: HomeFixtureData.cardNames[index + 1],
              cents: cents,
              color: HomeFixtureData.cardColors[index + 1],
            ),
      },
    );

DashboardBucket _guestMonthBucket(DateTime month) {
  final totals = <int, int>{};
  for (final purchase in _fixturePurchases(month)) {
    totals.update(
      purchase.card,
      (cents) => cents + purchase.cents,
      ifAbsent: () => purchase.cents,
    );
  }
  return _guestBucket(month, totals);
}

final _guestYearlyBuckets = List<DashboardBucket>.unmodifiable([
  for (var number = 1; number <= 12; number++)
    _guestMonthBucket(DateTime.utc(2026, number)),
]);

DashboardSummary dashboardFixtureSummary(DateTime month) {
  final start = DateTime.utc(month.year, month.month);
  final end = DateTime.utc(month.year, month.month + 1, 0);
  final totals = <int, int>{};
  final categories = <String, int>{};
  final days = <DateTime, Map<int, int>>{};
  for (final entry in _fixturePurchases(month)) {
    totals.update(
      entry.card,
      (value) => value + entry.cents,
      ifAbsent: () => entry.cents,
    );
    (days[entry.date] ??= {}).update(
      entry.card,
      (value) => value + entry.cents,
      ifAbsent: () => entry.cents,
    );
    final name = switch (entry.merchant) {
      'Shell' || 'Metro fare' => 'Transport',
      'Sweetgreen' ||
      'Blue Bottle Coffee' ||
      'Neighborhood restaurant' => 'Dining',
      'Trader Joe’s' || 'Costco' || 'Local bakery' => 'Food',
      'Target' => 'Living',
      _ => 'Other',
    };
    categories.update(
      name,
      (value) => value + entry.cents,
      ifAbsent: () => entry.cents,
    );
  }
  final total = totals.values.fold<int>(0, (sum, cents) => sum + cents);
  final sortedMethods = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final sortedCategories = categories.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return DashboardSummary(
    monthlySpendingCents: total,
    paymentMethodTotals: {
      for (final entry in sortedMethods)
        DashboardFixtureData.paymentMethodIds[entry.key - 1]: entry.value,
    },
    monthComparison: DashboardMonthComparison(
      current: (start: DateTime.utc(2026, 8, 1), end: dashboardFixtureToday, cents: 81245),
      previous: (start: DateTime.utc(2026, 7, 1), end: DateTime.utc(2026, 7, 24), cents: 95000),
      monthEnd: DateTime.utc(2026, 8, 31),
    ),
    statements: [
      DashboardStatement(
        paymentMethodId: DashboardFixtureData.paymentMethodIds.first,
        name: HomeFixtureData.cardNames[1],
        color: HomeFixtureData.cardColors[1],
        totalCents: 48230,
        start: DateTime.utc(2026, 8, 6),
        end: DateTime.utc(2026, 9, 5),
        spentThrough: DateTime.utc(2026, 8, 24),
      ),
      DashboardStatement(
        paymentMethodId: DashboardFixtureData.paymentMethodIds[1],
        name: HomeFixtureData.cardNames[2],
        color: HomeFixtureData.cardColors[2],
        totalCents: 9620,
        start: DateTime.utc(2026, 8, 16),
        end: DateTime.utc(2026, 9, 15),
        spentThrough: DateTime.utc(2026, 8, 24),
      ),
    ],
    daily: [
      for (
        var day = start;
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))
      )
        _guestBucket(day, days[day] ?? const {}),
    ],
    yearly: month.year == 2026
        ? _guestYearlyBuckets
        : [
            for (var number = 1; number <= 12; number++)
              DashboardBucket(date: DateTime.utc(month.year, number), cents: 0),
          ],
    paymentMethods: [
      for (final entry in sortedMethods)
        (
          name: HomeFixtureData.cardNames[entry.key],
          cents: entry.value,
          color: HomeFixtureData.cardColors[entry.key],
        ),
    ],
    categories: [
      for (final (index, entry) in sortedCategories.indexed)
        (
          name: entry.key,
          cents: entry.value,
          color: dashboardCategoryColors[index],
        ),
    ],
  );
}

const _guestSpending = {
  3: 174220,
  4: 196000,
  5: 210000,
  6: 185000,
  7: 242200,
  8: 81245,
};

Map<DateTime, int> dashboardFixtureIncome() => {
  for (var month = 3; month <= 7; month++) DateTime.utc(2026, month): 240000,
  DateTime.utc(2026, 8): 76745,
};

/// 테스트 화면에서 회원 조회를 고정된 거래 데이터로 대체한다.
void installDashboardFixture() {
  final previous = DashboardRepository.instance;
  final api = ApiClient(
    baseUrl: Uri.parse('https://example.test'),
    accessToken: () => null,
  );
  DashboardRepository.instance = _DashboardFixtureRepository(api);
  addTearDown(() {
    DashboardRepository.instance = previous;
    api.close();
  });
}

class _DashboardFixtureRepository extends DashboardRepository {
  const _DashboardFixtureRepository(super.api);

  @override
  Future<DashboardSummary> load(DateTime today, {DateTime? month}) =>
      SynchronousFuture(dashboardFixtureSummary(month ?? today));

  @override
  Future<List<PaymentMethod>> loadWallet() async => dashboardFixtureMethods();

  @override
  Future<DashboardPaymentPeriod> loadPaymentPeriod(
    DateTime today, {
    required PaymentMethod method,
    required DateTime anchor,
  }) async => dashboardFixturePaymentPeriod(method, anchor);

  @override
  Future<Map<DateTime, int>> loadReceivedIncome(DateTime today) =>
      SynchronousFuture(dashboardFixtureIncome());
}

/// 거래 내역이 없어도 Wallet에서 찾을 수 있는 결제수단을 준비한다.
List<PaymentMethod> dashboardFixtureMethods() => [
  for (final (index, id) in DashboardFixtureData.paymentMethodIds.indexed)
    PaymentMethod(
      id: id,
      name: HomeFixtureData.cardNames[index + 1],
      color: '#${(HomeFixtureData.cardColors[index + 1].toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      type: index < 2 ? 'credit' : 'cash-like',
      closingDay: [5, 15, null, null][index],
    ),
];

/// 실제 응답처럼 결제수단별 일별 합계와 신용카드 사이클 경계를 반환한다.
DashboardPaymentPeriod dashboardFixturePaymentPeriod(PaymentMethod method, DateTime anchor) {
  final closingDay = method.closingDay;
  final month = DateTime.utc(anchor.year, anchor.month);
  final cycleMonth = closingDay != null && anchor.day > closingDay
      ? DateTime.utc(anchor.year, anchor.month + 1)
      : month;
  final window = closingDay == null
      ? CalendarWindow(month, DateTime.utc(month.year, month.month + 1))
      : CalendarWindow(
          DateTime.utc(cycleMonth.year, cycleMonth.month - 1, closingDay + 1),
          DateTime.utc(cycleMonth.year, cycleMonth.month, closingDay + 1),
        );
  final months = {
    for (final date in window.dates) DateTime.utc(date.year, date.month),
  };
  final daily = [
    for (final month in months)
      for (final day in dashboardFixtureSummary(month).daily)
        if (window.contains(day.date))
          DashboardBucket(
            date: day.date,
            cents: day.paymentMethods[method.id]?.cents ?? 0,
            paymentMethods: {method.id: ?day.paymentMethods[method.id]},
          ),
  ];
  return (
    summary: DashboardSummary(
      monthlySpendingCents: 0,
      statements: const [],
      daily: daily,
      yearly: const [],
      paymentMethods: const [],
      categories: [(name: method.name, color: HomeFixtureData.cardColors[1], cents: 1000)],
    ),
    cycle: closingDay == null ? null : (
      window: window,
      previousAnchor: window.start.subtract(const Duration(days: 1)),
      nextAnchor: window.endExclusive,
    ),
  );
}
