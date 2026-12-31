// KO: Dashboard 탭에 필요한 가계부 집계, 결제수단 목록, 카드 사이클, 확정 수입을 조회해 화면 모델로 변환한다. | EN: Loads ledger totals, payment methods, card cycles, and confirmed income and maps them to Dashboard models.

import '../../api/api_client.dart';
import '../../core/date_only.dart';
import '../../models/calendar_models.dart';
import '../calendar/http_calendar_data_source.dart';
import '../../dashboard/dashboard_color.dart';
import '../../models/dashboard_models.dart';
import '../../design_system/tokens.dart';
import '../../models/payment_method.dart';
import '../ledgers/ledger_repository.dart';
import '../payment_methods/payment_method_repository.dart';

const dashboardCategoryColors = [
  AppPalette.accentGreen,
  AppPalette.accentOrange,
  AppPalette.accentMagenta,
  AppPalette.accentYellow,
  AppTokens.borderStrong,
];

class DashboardRepository {
  const DashboardRepository(this.api);
  static DashboardRepository? instance;

  final ApiClient api;

  Future<String> _ledgerId() async {
    final ledgers = await LedgerRepository(api).list();
    if (ledgers.length != 1) {
      throw StateError('Expected one accessible ledger');
    }
    return ledgers.single.id;
  }

  Future<DashboardSummary> load(DateTime today, {DateTime? month}) async {
    final ledgerId = await _ledgerId();
    return _summary(await _fetch(ledgerId, today, month: month));
  }

  Future<Map<String, dynamic>> _fetch(
    String ledgerId,
    DateTime today, {
    DateTime? month,
    String? paymentMethodId,
    CalendarWindow? categoryWindow,
  }) async => await api.getJson(
    ['ledgers', ledgerId, 'dashboard'],
    queryParameters: {
      'as_of': calendarDateKey(today),
      if (month != null) ...{
        'month': calendarDateKey(month),
        'year': '${month.year}',
      },
      'payment_method_id': ?paymentMethodId,
      if (categoryWindow != null) ...{
        'category_start': calendarDateKey(categoryWindow.start),
        'category_end': calendarDateKey(categoryWindow.endInclusive),
      },
    },
  ) as Map<String, dynamic>;

  /// 거래가 없는 카드도 캐러셀에 나오도록 Wallet 목록을 사용한다.
  Future<List<PaymentMethod>> loadWallet() =>
      PaymentMethodRepository.instance.listPaymentMethods();

  /// 신용카드는 서버의 사이클, 현금성 결제수단은 달력 월로 조회한다.
  Future<DashboardPaymentPeriod> loadPaymentPeriod(
    DateTime today, {
    required PaymentMethod method,
    required DateTime anchor,
  }) async {
    final ledgerId = await _ledgerId();
    if (method.type != 'credit') {
      final result = await _fetch(
        ledgerId,
        today,
        month: anchor,
        paymentMethodId: method.id,
      );
      return (summary: _summary(result), cycle: null);
    }

    final period = await HttpCalendarDataSource(api).loadCalendar(
      ledgerId: ledgerId,
      anchorDate: anchor,
      paymentMethodId: method.id,
    );
    final result = await _fetch(
      ledgerId,
      today,
      paymentMethodId: method.id,
      categoryWindow: period.window,
    );
    final color = parseDashboardColor(method.color);
    return (
      summary: _summary(
        result,
        daily: [
          for (final date in period.window.dates)
            DashboardBucket(
              date: date,
              cents: period.days[date]?.spendingCents ?? 0,
              paymentMethods: {
                if (period.days[date]?.spendingCents case final cents?)
                  method.id: (name: method.name, cents: cents, color: color),
              },
            ),
        ],
      ),
      cycle: (
        window: period.window,
        previousAnchor: period.previousAnchorDate,
        nextAnchor: period.nextAnchorDate,
      ),
    );
  }

  /// 파이 차트와 캐러셀에 필요한 집계를 같은 응답에서 읽는다.
  DashboardSummary _summary(
    Map<String, dynamic> result, {
    List<DashboardBucket>? daily,
  }) {
    final monthly = result['payment_method_breakdown'] as Map<String, dynamic>;
    final methods = (monthly['payment_methods'] as List<dynamic>?) ?? const [];
    final statements = result['card_statements'] as List<dynamic>;
    final pace = (result['cycle_pace'] as List<dynamic>?) ?? const [];
    final allPace = pace
        .cast<Map<String, dynamic>>()
        .where((entry) => entry['mode'] == 'all')
        .firstOrNull;
    final categories =
        result['category_breakdown']['categories'] as List<dynamic>;
    return DashboardSummary(
      monthlySpendingCents: monthly['total_cents'] as int,
      monthComparison: allPace == null
          ? null
          : DashboardMonthComparison.fromJson(allPace),
      paymentMethodTotals: {
        for (final method in methods)
          method['payment_method_id'] as String: method['total_cents'] as int,
      },
      statements: List.unmodifiable(
        statements.map(
          (item) => DashboardStatement.fromJson(item as Map<String, dynamic>),
        ),
      ),
      daily: daily ?? _buckets(result['monthly_spending']),
      yearly: _buckets(result['yearly_spending']),
      paymentMethods: [
        for (final method in methods) _paymentMethodAmount(method),
      ],
      categories: [
        for (final (index, category) in categories.indexed)
          (
            name: category['name'] as String,
            cents: category['amount_cents'] as int,
            color:
                dashboardCategoryColors[index % dashboardCategoryColors.length],
          ),
      ],
    );
  }

  static List<DashboardBucket> _buckets(Map<String, dynamic> chart) => [
    for (final bucket in chart['buckets'] as List<dynamic>)
      DashboardBucket(
        date: parseCalendarDate(bucket['date'] as String),
        cents: bucket['total_cents'] as int,
        paymentMethods: {
          for (final method
              in bucket['payment_methods'] as List<dynamic>? ?? const [])
            method['payment_method_id'] as String: _paymentMethodAmount(method),
        },
      ),
  ];

  static DashboardAmount _paymentMethodAmount(Map<String, dynamic> method) => (
    name: method['name'] as String,
    cents: method['total_cents'] as int,
    color: parseDashboardColor(method['color'] as String),
  );

  Future<Map<DateTime, int>> loadReceivedIncome(DateTime today) async {
    final ledgerId = await _ledgerId();
    final records = await api.getJson([
      'ledgers',
      ledgerId,
      'income-records',
    ]) as List<dynamic>;
    final monthly = <DateTime, int>{};
    for (final record in records) {
      final date = parseCalendarDate(record['received_at'] as String);
      if (date.isAfter(calendarDate(today))) continue;
      final month = DateTime.utc(date.year, date.month);
      final amount = record['amount_cents'] as int;
      monthly.update(month, (value) => value + amount, ifAbsent: () => amount);
    }
    return monthly;
  }
}
