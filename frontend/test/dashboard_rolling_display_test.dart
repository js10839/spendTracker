import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/dashboard/dashboard_analytics.dart';
import 'package:spending_tracker/dashboard/dashboard_preview_data.dart';
import 'package:spending_tracker/dashboard/dashboard_models.dart';
import 'package:spending_tracker/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/design_system/tokens.dart';

void main() {
  testWidgets('Spending 박스는 기간과 데이터 유무가 바뀌어도 같은 크기를 유지한다', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const empty = DashboardSummary(monthlySpendingCents: 0, rollingSpendingCents: 0, statements: [], daily: [], yearly: [], paymentMethods: [], categories: []);

    /// 실제 대시보드와 같은 좌우 여백에서 Spending 박스를 측정한다.
    Future<Size> cardSize(DashboardSummary summary, {required bool rolling}) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: DashboardAnalytics(
          key: ValueKey(rolling),
          summary: summary,
          rolling: rolling,
          cashFlow: Future.value(null),
          onRetryCashFlow: () {},
        ),
      ))));
      await tester.pumpAndSettle();
      return tester.getSize(find.byKey(const Key('dashboard-spending-card')));
    }

    for (final width in [320.0, 402.0]) {
      tester.view.physicalSize = Size(width, 874);
      final monthly = await cardSize(dashboardGuestSummary(dashboardGuestToday), rolling: false);
      expect(find.text('Week'), findsOneWidget);
      expect(await cardSize(dashboardGuestSummary(dashboardGuestToday, rolling: true), rolling: true), monthly);
      expect(find.text('Week'), findsNothing);
      expect(await cardSize(empty, rolling: true), monthly);
      expect(await cardSize(empty, rolling: false), monthly);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('최근 30일에는 기간 전환 없이 범위 내 일별 지출을 표시한다', (tester) async {
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
      if (request.url.path == '/ledgers') return http.Response('[{"id":"personal","name":"Personal"}]', 200);
      Map<String, dynamic> day(String date, int cents) => {'date': date, 'total_cents': cents, 'payment_methods': []};
      final december = request.url.queryParameters['month'] == '2025-12-01';
      return http.Response(jsonEncode({
        'spending_30_days': {'total_cents': 1000},
        'payment_method_breakdown': {'total_cents': 0, 'payment_methods': []},
        'monthly_spending': {'buckets': december ? [day('2025-12-06', 9999), day('2025-12-07', 1000), day('2025-12-20', -300)] : [day('2026-01-05', 300)]},
        'yearly_spending': {'buckets': [day('2025-12-01', 10999)]},
        'category_breakdown': {'categories': []}, 'card_statements': [],
      }), 200);
    }));
    addTearDown(api.close);
    final summary = await DashboardRepository(api).loadPast30Days(DateTime(2026, 1, 5));
    expect(summary.daily.map((day) => day.cents), [1000, -300, 300]);
    expect(summary.daily.fold<int>(0, (sum, day) => sum + day.cents), summary.rollingSpendingCents);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DashboardAnalytics(summary: summary, rolling: true, cashFlow: Future.value(null), onRetryCashFlow: () {})))));
    await tester.pumpAndSettle();
    expect(find.text('Day'), findsNothing);
    expect(find.text('Week'), findsNothing);
    expect(find.text('Month'), findsNothing);
    expect(find.bySemanticsLabel(r'Dec 7, $10.00'), findsOneWidget);
    expect(find.bySemanticsLabel(r'Dec 20, -$3.00'), findsOneWidget);
    expect(find.bySemanticsLabel(r'Jan 5, $3.00'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DashboardAnalytics(summary: summary, rolling: false, cashFlow: Future.value(null), onRetryCashFlow: () {})))));
    await tester.pumpAndSettle();
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
  });
}
