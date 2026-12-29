import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/dashboard/dashboard_analytics.dart';
import 'package:spending_tracker/models/dashboard_models.dart';

import 'support/dashboard_fixtures.dart';

void main() {
  testWidgets('빈 Spending 카드는 실제 차트 높이와 일치한다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    /// 같은 카드 여백에서 데이터 유무에 따른 높이를 비교한다.
    Future<Size> cardSize(DashboardSummary summary) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: DashboardAnalytics(
                summary: summary,
                showAll: false,
                month: DateTime.utc(2026, 8),
                today: dashboardFixtureToday,
                receivedIncome: Future.value({}),
                onRetryCashFlow: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getSize(find.byKey(const Key('dashboard-spending-card')));
    }

    final emptySize = await cardSize(const DashboardSummary.empty());
    expect(find.text('No spending for this period'), findsNWidgets(2));
    expect(
      await cardSize(dashboardFixtureSummary(DateTime.utc(2026, 8))),
      emptySize,
    );
    expect(find.text('Day'), findsNothing);
    expect(find.text('Week'), findsNothing);
    expect(find.text('Month'), findsNothing);
    expect(find.text('By card'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('수입 대비 지출은 이전 반기의 월별 합계를 조회하고 미래 월은 선택할 수 없다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final january = DateTime.utc(2026, 1);
    final february = DateTime.utc(2026, 2);
    final december = DateTime.utc(2025, 12);
    final loadedYears = <int>{};
    DateTime? tappedMonth;
    final previousYear = Future.value([
      DashboardBucket(date: december, cents: 2500),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardAnalytics(
              summary: DashboardSummary(
                monthlySpendingCents: 1000,
                statements: const [],
                daily: const [],
                yearly: [
                  DashboardBucket(date: january, cents: 1000),
                  DashboardBucket(date: february, cents: 2000),
                ],
                paymentMethods: const [],
                categories: const [],
              ),
              showAll: true,
              month: january,
              today: DateTime.utc(2026, 1, 5),
              receivedIncome: Future.value({
                january: 2000,
                february: 5000,
                december: 5500,
              }),
              onRetryCashFlow: () {},
              onSelectMonth: (date) => tappedMonth = date,
              loadSpendingYear: (year, _) {
                loadedYears.add(year);
                return previousYear;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pager = find.byKey(const Key('dashboard-cash-flow-month-pager'));
    await tester.ensureVisible(pager);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(r'Jan 2026, net +$10.00').hitTestable(),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('^Feb 2026, net')), findsNothing);
    final futureMonth = find
        .descendant(of: pager, matching: find.text('Feb'))
        .hitTestable();
    await tester.tap(futureMonth);
    await tester.pumpAndSettle();
    expect(tappedMonth, isNull);
    expect(find.text(r'+$10.00'), findsOneWidget);
    expect(loadedYears, isEmpty);

    await tester.drag(pager, const Offset(230, 0));
    await tester.pumpAndSettle();
    expect(loadedYears, {2025});
    final decemberBar = find
        .bySemanticsLabel(r'Dec 2025, net +$30.00')
        .hitTestable();
    expect(decemberBar, findsOneWidget);
    await tester.tap(decemberBar);
    await tester.pumpAndSettle();
    expect(tappedMonth, december);
    expect(find.text(r'+$10.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
