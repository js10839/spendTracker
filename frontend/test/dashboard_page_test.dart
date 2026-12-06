import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/dashboard/dashboard_analytics.dart';
import 'package:spending_tracker/dashboard/dashboard_page.dart';
import 'package:spending_tracker/dashboard/dashboard_models.dart';
import 'package:spending_tracker/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/home/home_format.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/design_system/bottom_navigation.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/main.dart';

import 'support/dashboard_fixtures.dart';

void main() {
  testWidgets(
    '게스트 대시보드는 홈에서 열리고 지출·내역·수입 차트를 빈 상태로 표시한다',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);

      appRouter.go('/', extra: const GuestHomeAccess());
      await tester.pumpWidget(const SpendingTrackerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dashboard'));
      await tester.pump();
      // 탭을 누른 직후 새 화면만 표시되고 이전 화면은 유지된다.
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
      expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);
      final nav = find.byType(AppBottomNavigation);
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 1);
      await tester.pumpAndSettle();
      expect(find.text(r'$0.00'), findsWidgets);
      expect(find.byKey(const Key('dashboard-statement-carousel')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('dashboard-spending-card')), matching: find.text('Spending')), findsOneWidget);
      expect(find.text('By card'), findsOneWidget);
      expect(find.text('Category breakdown'), findsOneWidget);
      expect(find.text('No spending for this period'), findsNWidgets(3));
      for (final period in ['Week', 'Month', 'Day']) {
        final toggle = find.text(period);
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      final cashFlow = find.text('Net by month');
      await tester.ensureVisible(cashFlow);
      await tester.pumpAndSettle();
      expect(cashFlow.hitTestable(), findsOneWidget);
      expect(find.text('Cash flow unavailable'), findsNothing);
      expect(find.textContaining('NaN'), findsNothing);
      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(find.byType(DashboardPage), findsNothing);
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 0);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('No spending for this period'), findsWidgets);

      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 3);
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 1);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 4);
      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 3);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('대시보드 섹션의 제목과 화살표는 화면 이동 없이 공통 토스트를 표시한다', (tester) async {
    installDashboardFixture();
    await tester.pumpWidget(MaterialApp(home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday, onHome: () {}, onProfile: () {})));
    await tester.pumpAndSettle();
    final spendingTitle = find.descendant(
      of: find.byKey(const Key('dashboard-spending-card')),
      matching: find.text('Spending'),
    );
    for (final action in [spendingTitle, find.byTooltip('By card details'), find.byTooltip('Category breakdown details')]) {
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.text('Coming soon'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Coming soon'), findsNothing);
    }
  });

  testWidgets('Dashboard changes chart resolution, period and cash month', (
    tester,
  ) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday, onHome: () {}, onProfile: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aug 2026'), findsOneWidget);
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.text('23'), findsOneWidget);
    await tester.tap(find.text('Month'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('23'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Jan'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Jul 2026'), findsOneWidget);
    expect(find.text(r'$812.45'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Aug 2026'), findsOneWidget);

    await tester.ensureVisible(find.text('Net by month'));
    await tester.pumpAndSettle();
    expect(find.text(r'−$45.00'), findsOneWidget);
    await tester.ensureVisible(find.text('Mar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    expect(find.text(r'+$657.80'), findsNothing);
    await tester.pump(const Duration(milliseconds: 125));
    expect(find.text(r'+$657.80'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Day, Week and Month keep the selected bar in color', (
    tester,
  ) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday, onHome: () {}, onProfile: () {}),
      ),
    );
    await tester.pumpAndSettle();

    Finder bar(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label?.startsWith('$label, ') ?? false),
    );
    Set<Color?> colors(Finder bar) => tester
        .widgetList<DecoratedBox>(
          find.descendant(of: bar, matching: find.byType(DecoratedBox)),
        )
        .map((box) => (box.decoration as BoxDecoration).color)
        .toSet();

    for (final (range, firstLabel, secondLabel) in [
      ('Day', 'Aug 1', 'Aug 2'),
      ('Week', 'Aug 1', 'Aug 2'),
      ('Month', 'Mar', 'Apr'),
    ]) {
      final rangeButton = find.text(range);
      await tester.tap(rangeButton);
      await tester.pumpAndSettle();
      final first = bar(firstLabel);
      final second = bar(secondLabel);
      final firstColors = colors(first);
      final secondColors = colors(second);
      expect(firstColors.length, greaterThan(1));
      expect(secondColors.length, greaterThan(1));
      expect(firstColors, isNot(contains(AppTokens.borderStrong)));
      expect(secondColors, isNot(contains(AppTokens.borderStrong)));

      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<Semantics>(first).properties.selected, isTrue);
      final firstTotal = tester
          .widget<Semantics>(first)
          .properties
          .label!
          .substring(firstLabel.length + 2);
      expect(find.text(firstTotal), findsWidgets);
      expect(colors(first), firstColors);
      expect(colors(second), {AppTokens.borderStrong});

      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<Semantics>(first).properties.selected, isFalse);
      expect(colors(first), firstColors);
      expect(colors(second), secondColors);
    }
  });

  testWidgets('Spending stacks use one net-spending order per date range', (
    tester,
  ) async {
    const alpha = AppPalette.accentSky;
    const zed = AppPalette.accentOrange;
    DashboardBucket bucket(int month, int day, int alphaCents, int zedCents) =>
        DashboardBucket(
          date: DateTime.utc(2026, month, day),
          cents: alphaCents + zedCents,
          paymentMethods: {
            'alpha': (name: 'Alpha', cents: alphaCents, color: alpha),
            'zed': (name: 'Zed', cents: zedCents, color: zed),
          },
        );
    final aug2 = bucket(8, 2, 900, 100);
    final aug3 = bucket(8, 3, -800, 400);
    final aug9 = bucket(8, 9, 350, 200);
    final yearly = [bucket(8, 1, 450, 700), bucket(9, 1, 1000, 50)];

    Future<void> show(
      List<DashboardBucket> daily, {
      required bool rolling,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardAnalytics(
                summary: DashboardSummary(
                  monthlySpendingCents: 0,
                  rollingSpendingCents: 0,
                  statements: const [],
                  daily: daily,
                  yearly: yearly,
                  paymentMethods: const [],
                  categories: const [],
                ),
                rolling: rolling,
                cashFlow: Future.value(null),
                onRetryCashFlow: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    void expectStack(String label, List<Color> order) {
      final bar = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            (widget.properties.label?.startsWith('$label, ') ?? false),
      );
      expect(bar, findsOneWidget);
      final segments = find.descendant(
        of: bar,
        matching: find.byType(DecoratedBox),
      );
      expect(
        tester.widgetList<DecoratedBox>(segments).map(
          (segment) => (segment.decoration as BoxDecoration).color,
        ),
        order,
      );
    }

    await show([aug2, aug3, aug9], rolling: false);
    expectStack('Aug 2', [zed, alpha]);
    expectStack('Aug 9', [zed, alpha]);

    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expectStack('Aug 2', [zed, alpha]);
    expectStack('Aug 9', [zed, alpha]);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expectStack('Aug', [alpha, zed]);
    expectStack('Sep', [alpha, zed]);

    await show([bucket(7, 26, 1000, 100), aug2, aug3], rolling: true);
    expectStack('Jul 26', [alpha, zed]);
    expectStack('Aug 2', [alpha, zed]);
  });

  testWidgets('Period pills resize and restore the applied month', (
    tester,
  ) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday, onHome: () {}, onProfile: () {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Jul 2026'), findsOneWidget);
    final rollingPill = find.byKey(const Key('dashboard-rolling-pill'));
    final monthPill = find.byKey(const Key('dashboard-month-pill'));
    final collapsed = tester.getSize(rollingPill).width;
    final expanded = tester.getSize(monthPill).width;
    final clock = find.byTooltip('Show past 30 days');
    final clockCenter = tester.getCenter(clock);

    await tester.tap(clock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(
      tester.getSize(rollingPill).width,
      inExclusiveRange(collapsed, expanded),
    );
    expect(find.text('Spent this month'), findsOneWidget);
    expect(tester.getCenter(clock), clockCenter);
    expect(
      tester.getTopLeft(monthPill).dx - tester.getTopRight(rollingPill).dx,
      closeTo(8, .1),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(rollingPill).width, closeTo(expanded, .1));
    expect(
      find.text('Past 30 days (Jul 26 – Aug 24)', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('7/26'), findsOneWidget);

    final firstDay = dashboardFixtureSummary(
      dashboardFixtureToday,
      rolling: true,
    ).daily.first;
    final dayBar = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label ==
              'Jul 26, ${formatHomeMoney(firstDay.cents)}',
    );
    await tester.ensureVisible(dayBar);
    await tester.pumpAndSettle();
    expect(
      firstDay.paymentMethods.values.map((method) => method.name),
      contains('Cash'),
    );
    for (final method in firstDay.paymentMethods.values) {
      final segment = find.descendant(
        of: dayBar,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color == method.color,
        ),
      );
      expect(segment, findsOneWidget);
    }
    await tester.tap(dayBar);
    await tester.pumpAndSettle();
    expect(find.text(formatHomeMoney(firstDay.cents)), findsOneWidget);
    for (final method in firstDay.paymentMethods.values) {
      expect(find.text(method.name), findsWidgets);
      expect(find.text(formatHomeMoney(method.cents)), findsOneWidget);
    }

    await tester.ensureVisible(find.byTooltip('Show calendar month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show calendar month'));
    await tester.pumpAndSettle();
    expect(tester.getSize(rollingPill).width, closeTo(collapsed, .1));
    expect(find.text('Jul 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Past 30 days anchors cash flow to the current month', (
    tester,
  ) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday, onHome: () {}, onProfile: () {}),
      ),
    );
    await tester.pumpAndSettle();

    Finder selectedCashMonth(String month) => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.selected == true &&
          (widget.properties.label?.startsWith('$month 2026, net ') ?? false),
    );

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(selectedCashMonth('Jul'), findsOneWidget);
    expect(find.text(r'−$22.00'), findsOneWidget);

    await tester.tap(find.byTooltip('Show past 30 days'));
    await tester.pumpAndSettle();
    expect(selectedCashMonth('Aug'), findsOneWidget);
    expect(find.text(r'−$45.00'), findsOneWidget);

    await tester.tap(find.byTooltip('Show calendar month'));
    await tester.pumpAndSettle();
    expect(selectedCashMonth('Jul'), findsOneWidget);
    expect(find.text(r'−$22.00'), findsOneWidget);
  });

  test(
    'Rolling periods combine three calendar months and keep signed totals',
    () async {
      final requests = <String>[];
      final api = ApiClient(
        baseUrl: Uri.parse('https://example.com'),
        accessToken: () => 'test-token',
        client: MockClient((request) async {
          if (request.url.path == '/ledgers') {
            return http.Response('[{"id":"personal","name":"Personal"}]', 200);
          }
          final query = request.url.queryParameters;
          final month = query['month']!;
          requests.add(month);
          if (month == '2026-03-01') {
            expect(query['category_start'], '2026-01-31');
            expect(query['category_end'], '2026-03-01');
          }
          Map<String, Object> day(String date, int amount, {int cash = 0}) => {
            'date': date,
            'total_cents': amount,
            'payment_methods': [
              {
                'payment_method_id': 'card',
                'name': 'Card',
                'color': '#5AD4FC',
                'total_cents': amount - cash,
              },
              if (cash != 0)
                {
                  'payment_method_id': 'cash',
                  'name': 'Cash',
                  'color': '#FFA052',
                  'total_cents': cash,
                },
            ],
          };
          final buckets = switch (month) {
            '2026-01-01' => [day('2026-01-30', 9900), day('2026-01-31', 1000)],
            '2026-02-01' => [day('2026-02-01', -300, cash: 400)],
            _ => [day('2026-03-01', 100), day('2026-03-02', 0)],
          };
          return http.Response(
            jsonEncode({
              'spending_30_days': {'total_cents': 800},
              'payment_method_breakdown': {'total_cents': 100},
              'monthly_spending': {'buckets': buckets},
              'yearly_spending': {'buckets': []},
              'category_breakdown': {
                'categories': [
                  {'name': 'Refund', 'amount_cents': -300},
                ],
              },
              'card_statements': [],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);

      final period = await DashboardRepository(api)
          .loadPast30Days(DateTime(2026, 3, 1));
      expect(
        requests,
        unorderedEquals(['2026-01-01', '2026-02-01', '2026-03-01']),
      );
      expect(period.daily.map((day) => day.cents), [1000, -300, 100]);
      expect(period.daily[1].paymentMethods, {
        'card': (name: 'Card', cents: -700, color: const Color(0xFF5AD4FC)),
        'cash': (name: 'Cash', cents: 400, color: const Color(0xFFFFA052)),
      });
      expect(period.paymentMethods.map((method) => method.cents), [400, 400]);
      expect(period.rollingSpendingCents, 800);
      expect(period.categories.single.cents, -300);
    },
  );

  test(
    'Dashboard uses the month breakdown total and card cycle dates',
    () async {
      final api = ApiClient(
        baseUrl: Uri.parse('https://example.com'),
        accessToken: () => 'test-token',
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer test-token');
          if (request.url.path == '/ledgers') {
            return http.Response('[{"id":"personal","name":"Personal"}]', 200);
          }
          expect(request.url.path, '/ledgers/personal/dashboard');
          expect(request.url.queryParameters, {
            'as_of': '2026-08-24',
            'month': '2026-08-01',
            'year': '2026',
          });
          return http.Response('''
          {"spending_30_days":{"total_cents":54000},
           "payment_method_breakdown":{"total_cents":5678,"payment_methods":[]},
           "monthly_spending":{"buckets":[{"date":"2026-08-24","total_cents":5678}]},
           "yearly_spending":{"buckets":[{"date":"2026-08-01","total_cents":5678,
             "payment_methods":[{"payment_method_id":"cash","name":"Cash","color":"#FFA052",
               "total_cents":5678}]}]},
           "category_breakdown":{"categories":[{"name":"Refund","amount_cents":-500}]},
           "card_statements":[{"name":"Amex","color":"#5AD4FC","total_cents":9620,
             "start_date":"2026-08-16","end_date":"2026-09-15",
             "spent_through":"2026-08-24","top_categories":[]}]}
          ''', 200);
        }),
      );
      addTearDown(api.close);

      final dashboard = await DashboardRepository(api)
          .load(DateTime(2026, 8, 24), month: DateTime(2026, 8, 1));
      expect(dashboard.monthlySpendingCents, 5678);
      expect(dashboard.statements.single.totalCents, 9620);
      expect(dashboard.statements.single.end, DateTime.utc(2026, 9, 15));
      expect(dashboard.daily.single.cents, 5678);
      expect(dashboard.yearly.single.paymentMethods['cash'], (
        name: 'Cash',
        cents: 5678,
        color: const Color(0xFFFFA052),
      ));
      expect(dashboard.categories.single.cents, -500);
    },
  );
}
