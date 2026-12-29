
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/dashboard/dashboard_analytics.dart';
import 'package:spending_tracker/dashboard/dashboard_page.dart';
import 'package:spending_tracker/models/dashboard_models.dart';
import 'package:spending_tracker/data/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/dashboard/widgets/dashboard_statement_card.dart';
import 'package:spending_tracker/dashboard/widgets/dashboard_spending_chart.dart';
import 'package:spending_tracker/models/payment_method.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/design_system/bottom_navigation.dart';
import 'package:spending_tracker/home/home_format.dart';
import 'package:spending_tracker/design_system/page_indicator.dart';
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
      expect(find.byKey(const ValueKey('dashboard-all-cards')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('dashboard-spending-card')), matching: find.text('Spending')), findsOneWidget);
      expect(find.text('By card'), findsOneWidget);
      expect(find.text('Category breakdown'), findsOneWidget);
      expect(find.text('No spending for this period'), findsNWidgets(3));
      expect(find.text('Day'), findsNothing);
      expect(find.text('Week'), findsNothing);
      expect(find.text('Month'), findsNothing);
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
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('캐러셀의 첫 카드와 마지막 카드는 중앙에 정착하고 양 끝에서 밀리지 않는다 ($platform)', (tester) async {
    installDashboardFixture();
      tester.view.physicalSize = Size(platform == TargetPlatform.iOS ? 402 : 375, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: platform),
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday),
      ));
      await tester.pumpAndSettle();

      final carousel = find.byKey(const Key('dashboard-statement-carousel'));
      final position = tester.widget<PageView>(carousel).controller!.position;
      final indicator = find.byType(AppPageIndicator);
      final methods = dashboardFixtureMethods();
      final center = tester.view.physicalSize.width / 2;
      final first = find.byKey(const ValueKey('dashboard-all-cards'));
      final firstRect = tester.getRect(first);
      expect(firstRect.center.dx, closeTo(center, .01));
      expect(firstRect.left, closeTo(AppSpacing.xl, .01));
      expect(firstRect.height, 208);
      expect(tester.getRect(find.descendant(of: first, matching: find.byType(SvgPicture))).right,
          closeTo(firstRect.right - AppSpacing.xl, .01));
      final secondRect = tester.getRect(find.byKey(ValueKey(methods.first.id)));
      expect(secondRect.left - firstRect.right, closeTo(AppSpacing.md, .01));
      expect(find.descendant(of: carousel, matching: find.byType(StretchingOverscrollIndicator)), findsNothing);
      expect(find.descendant(of: carousel, matching: find.byType(GlowingOverscrollIndicator)), findsNothing);

      // 손을 떼기 전에 검사해야 경계를 넘었다가 되돌아오는 동작을 잡을 수 있다.
      final firstDrag = await tester.startGesture(tester.getCenter(carousel));
      await firstDrag.moveBy(const Offset(60, 0));
      await firstDrag.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(position.pixels, position.minScrollExtent);
      await firstDrag.up();
      await tester.pumpAndSettle();

      for (var index = 0; index < methods.length; index++) {
        await tester.timedDrag(carousel, const Offset(-420, 0), const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
      }
      final pages = tester.widget<AppPageIndicator>(indicator);
      expect(pages.count, methods.length + 1);
      expect(pages.activeIndex, pages.count - 1);
      expect(position.pixels, position.maxScrollExtent);
      expect(find.text('Add a card'), findsNothing);
      final last = find.byKey(ValueKey(methods.last.id));
      final lastRect = tester.getRect(last);
      expect(tester.getRect(find.descendant(of: last, matching: find.byType(SvgPicture))).right,
          closeTo(lastRect.right - AppSpacing.xl, .01));
      expect(lastRect.center.dx, closeTo(center, .01));
      expect(tester.view.physicalSize.width - lastRect.right, closeTo(AppSpacing.xl, .01));

      final lastDrag = await tester.startGesture(tester.getCenter(carousel));
      await lastDrag.moveBy(const Offset(-60, 0));
      await lastDrag.moveBy(const Offset(-100, 0));
      await tester.pump();
      expect(position.pixels, position.maxScrollExtent);
      await lastDrag.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('글자를 확대해도 모든 캐러셀 카드에서 화살표가 오른쪽에 정렬된다', (tester) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(320, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
        child: child!,
      ),
      home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday),
    ));
    await tester.pumpAndSettle();

    final controller = tester.widget<PageView>(
      find.byKey(const Key('dashboard-statement-carousel')),
    ).controller!;
    final cards = [const ValueKey('dashboard-all-cards'), ...dashboardFixtureMethods().map((method) => ValueKey(method.id))];
    for (final (page, key) in cards.indexed) {
      controller.jumpToPage(page);
      await tester.pumpAndSettle();
      final card = find.byKey(key);
      final chevron = find.descendant(of: card, matching: find.byType(SvgPicture));
      final bounds = tester.getRect(card);
      expect(bounds.height, greaterThan(208));
      expect(tester.getRect(chevron).right, closeTo(bounds.right - AppSpacing.xl, .01));
      final countdown = find.descendant(of: card, matching: find.textContaining('days left'));
      expect(tester.getRect(chevron).left - tester.getRect(countdown).right,
          closeTo(AppSpacing.sm, .01));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('대시보드 섹션의 제목과 화살표는 화면 이동 없이 공통 토스트를 표시한다', (tester) async {
    installDashboardFixture();
    await tester.pumpWidget(MaterialApp(home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday)));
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

  testWidgets('캐러셀이 집계 범위와 분석 섹션을 바꾼다', (tester) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: DashboardPage(
      isMember: true, referenceDate: dashboardFixtureToday,
    )));
    await tester.pumpAndSettle();

    final carousel = find.byKey(const Key('dashboard-statement-carousel'));
    final controller = tester.widget<PageView>(carousel).controller!;
    final analytics = find.byType(DashboardAnalytics);
    final periodPill = find.byKey(const Key('dashboard-month-pill'));
    Finder periodLabel(String label) => find.descendant(of: periodPill, matching: find.text(label));
    expect(find.text('All cards'), findsOneWidget);
    expect(find.text('Aug 2026'), findsOneWidget);
    expect(find.text(r'$137.55 less than last month'), findsOneWidget);
    expect(find.textContaining('14.5%'), findsNothing);
    final allCard = find.byKey(const ValueKey('dashboard-all-cards'));
    for (final (date, amount) in [('Aug 1–24', r'$812.45'), ('Jul 1–24', r'$950.00')]) {
      final dateLabel = find.descendant(of: allCard, matching: find.text(date));
      final row = find.ancestor(of: dateLabel, matching: find.byType(Row)).first;
      final amountLabel = find.descendant(of: row, matching: find.text(amount));
      final cardRect = tester.getRect(allCard);
      expect(tester.getRect(dateLabel).left, closeTo(cardRect.left + AppSpacing.xl, .01));
      expect(tester.getRect(amountLabel).right, closeTo(cardRect.right - AppSpacing.xl, .01));
    }
    expect(find.text('By card'), findsOneWidget);
    expect(find.text('Income vs. spending'), findsOneWidget);
    expect(find.byTooltip('Show past 30 days'), findsNothing);

    await tester.drag(carousel, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(DashboardStatementCard, 'Chase'), findsOneWidget);
    expect(find.text('Cycle 8/6 – 9/5'), findsOneWidget);
    expect(find.text('By card'), findsNothing);
    expect(find.text('Income vs. spending'), findsNothing);
    expect(tester.widget<DashboardAnalytics>(analytics).summary.daily.first.date, DateTime.utc(2026, 8, 6));

    await tester.tap(find.byTooltip('Previous cycle'));
    await tester.pumpAndSettle();
    expect(find.text('Cycle 7/6 – 8/5'), findsOneWidget);
    await tester.tap(find.byTooltip('Next cycle'));
    await tester.pumpAndSettle();
    expect(find.text('Cycle 8/6 – 9/5'), findsOneWidget);

    final methods = dashboardFixtureMethods();
    for (final index in [2, 3]) {
      controller.jumpToPage(index + 1);
      await tester.pumpAndSettle();
      expect(periodLabel('Aug 2026'), findsOneWidget);
      final card = find.byKey(ValueKey(methods[index].id));
      expect(tester.widget(card), isA<DashboardMonthlyPaymentCard>());
      final total = dashboardFixtureSummary(dashboardFixtureToday).paymentMethodTotals[methods[index].id]!;
      for (final label in ['7 days left', formatHomeMoney(total), 'Spent this month · Aug 1 – 31', '8/1', '8/31', 'Today']) {
        expect(find.descendant(of: card, matching: find.text(label)), findsOneWidget);
      }
      expect(find.text('By card'), findsNothing);
      expect(find.text('Income vs. spending'), findsNothing);
      final daily = tester.widget<DashboardAnalytics>(analytics).summary.daily;
      expect(daily.expand((day) => day.paymentMethods.keys).toSet(), {methods[index].id});
      final occupiedDay = daily.firstWhere((day) => day.cents != 0);
      final bar = find.bySemanticsLabel(RegExp('^Aug ${occupiedDay.date.day},')).hitTestable();
      final clip = find.descendant(of: bar, matching: find.byType(ClipRRect));
      expect(clip, findsOneWidget);
      expect(find.descendant(of: clip, matching: find.byType(ColoredBox)), findsNothing);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('Jul 2026'), findsOneWidget);
    }

    controller.jumpToPage(0);
    await tester.pumpAndSettle();
    expect(find.text('Aug 2026'), findsOneWidget);
    expect(find.text('By card'), findsOneWidget);
    expect(find.text('Income vs. spending'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('월 타임라인은 윤년의 마지막 날과 결제수단 색상을 사용한다', (tester) async {
    const color = AppPalette.accentOrange;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox(
      width: 330,
      height: 208,
      child: DashboardMonthlyPaymentCard(
        name: 'Cash',
        color: color,
        totalCents: 0,
        today: DateTime.utc(2028, 2, 29),
        onTap: () {},
      ),
    )))));
    expect(find.text('Month ends today'), findsOneWidget);
    expect(find.text('Spent this month · Feb 1 – 29'), findsOneWidget);
    expect(find.text('2/1'), findsOneWidget);
    expect(find.text('2/29'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    final marker = find.byWidgetPredicate((widget) {
      if (widget is! Container || widget.decoration is! BoxDecoration) return false;
      final decoration = widget.decoration! as BoxDecoration;
      return decoration.shape == BoxShape.circle && decoration.color == color;
    });
    expect(marker, findsOneWidget);
    expect(tester.getRect(marker).right, closeTo(
      tester.getRect(find.byType(DashboardMonthlyPaymentCard)).right - AppSpacing.xl,
      .01,
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cash Flow 반기에서 선택한 월로 전체 대시보드를 이동한다', (tester) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: DashboardPage(
      isMember: true, referenceDate: dashboardFixtureToday,
    )));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Net by month'));
    await tester.pumpAndSettle();
    expect(find.text(r'−$45.00'), findsOneWidget);
    final cashPager = find.byKey(const Key('dashboard-cash-flow-month-pager'));
    await tester.ensureVisible(cashPager);
    await tester.pumpAndSettle();
    for (final tick in ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']) {
      expect(find.descendant(of: cashPager, matching: find.text(tick)).hitTestable(), findsOneWidget);
    }
    expect(find.bySemanticsLabel(RegExp(r'^(Sep|Oct|Nov|Dec) 2026, net')), findsNothing);

    await tester.drag(cashPager, const Offset(230, 0));
    await tester.pumpAndSettle();
    expect(find.text('Aug 2026'), findsOneWidget);
    for (final tick in ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun']) {
      expect(find.descendant(of: cashPager, matching: find.text(tick)).hitTestable(), findsOneWidget);
    }
    expect(find.text(r'−$45.00'), findsOneWidget);
    final march = find.bySemanticsLabel(r'Mar 2026, net +$657.80').hitTestable();
    final marchInk = tester.widget<InkWell>(find.descendant(of: march, matching: find.byType(InkWell)));
    expect(marchInk.splashFactory, NoSplash.splashFactory);
    expect(marchInk.highlightColor, Colors.transparent);
    await tester.tap(march);
    await tester.pumpAndSettle();
    expect(find.text(r'+$657.80'), findsOneWidget);
    expect(find.text('Mar 2026'), findsOneWidget);
    final analytics = tester.widget<DashboardAnalytics>(find.byType(DashboardAnalytics));
    final marchSummary = dashboardFixtureSummary(DateTime.utc(2026, 3));
    expect(analytics.summary.paymentMethods, marchSummary.paymentMethods);
    expect(analytics.summary.categories, marchSummary.categories);

    await tester.ensureVisible(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Feb 2026'), findsOneWidget);
    await tester.ensureVisible(cashPager);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'Feb 2026, net $0.00').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('All 일별 막대는 선택 여부와 관계없이 결제수단 사이의 1px 구분선을 유지한다', (
    tester,
  ) async {
    installDashboardFixture();
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday),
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

    // 색이 있는 막대와 회색 막대 모두 하나의 외곽선 안에서 구간을 나눈다.
    void expectContinuousStack(Finder bar) {
      final clip = find.descendant(of: bar, matching: find.byType(ClipRRect));
      expect(clip, findsOneWidget);
      final segments = find.descendant(of: clip, matching: find.byType(DecoratedBox));
      final dividers = find.descendant(of: clip, matching: find.byType(ColoredBox));
      final dividerCount = segments.evaluate().length - 1;
      expect(dividers, findsExactly(dividerCount));
      final barWidth = tester.getSize(clip).width;
      for (var index = 0; index < dividerCount; index++) {
        expect(tester.getSize(dividers.at(index)), Size(barWidth, 1));
      }
      expect(
        tester.widgetList<DecoratedBox>(segments).map(
          (segment) => (segment.decoration as BoxDecoration).borderRadius,
        ),
        everyElement(isNull),
      );
    }

    final first = bar('Aug 1');
    final second = bar('Aug 2');
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(first).properties.selected, isTrue);
    final tooltip = find.byKey(const Key('dashboard-spending-tooltip'));
    expect(tester.getCenter(tooltip).dx, closeTo(tester.getCenter(first).dx, .01));
    expect(colors(first).length, greaterThan(1));
    expect(colors(first), isNot(contains(AppTokens.borderStrong)));
    expect(colors(second), {AppTokens.borderStrong});
    expectContinuousStack(first);
    expectContinuousStack(second);

    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(first).properties.selected, isFalse);
    expect(colors(first).length, greaterThan(1));
    expect(colors(second).length, greaterThan(1));
  });

  testWidgets('일별 결제수단을 같은 순서로 쌓고 환불은 0축 아래에 표시한다', (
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
      int month = 8,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardAnalytics(
                summary: DashboardSummary(
                  monthlySpendingCents: 0,
                  statements: const [],
                  daily: daily,
                  yearly: yearly,
                  paymentMethods: const [],
                  categories: const [],
                ),
                showAll: true,
                month: DateTime.utc(2026, month),
                today: DateTime.utc(2026, 9, 10),
                receivedIncome: Future.value(null),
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

    await show([aug2, aug3, aug9]);
    expectStack('Aug 2', [zed, alpha]);
    expectStack('Aug 3', [zed, alpha]);
    expectStack('Aug 9', [zed, alpha]);
    final refund = find.bySemanticsLabel(RegExp('^Aug 3,'));
    final segments = find.descendant(of: refund, matching: find.byType(DecoratedBox));
    expect(tester.getRect(segments.last).top, tester.getRect(segments.first).bottom);

    await show([bucket(7, 26, 1000, 100), aug2, aug3]);
    expectStack('Jul 26', [alpha, zed]);
    expectStack('Aug 2', [alpha, zed]);
  });

  testWidgets('소액 환불이 있어도 양수 눈금을 유지하고 정확한 환불액을 표시한다', (tester) async {
    tester.view.physicalSize = const Size(375, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> show(List<DashboardBucket> buckets, {int? selected}) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: DashboardSpendingChart(
        buckets: buckets,
        isCycle: false,
        today: DateTime.utc(2026, 12, 24),
        methodOrder: const [],
        selected: selected,
        onSelected: (_) {},
      ))));
      await tester.pumpAndSettle();
    }

    final spending = DashboardBucket(date: DateTime.utc(2026, 12, 2), cents: 4200);
    final refund = DashboardBucket(date: DateTime.utc(2026, 12, 3), cents: -540);
    await show([spending]);
    for (final label in [r'$50', r'$25', r'$0']) {
      expect(find.text(label), findsOneWidget);
    }

    await show([spending, refund], selected: 1);
    for (final label in [r'$50', r'$25', r'$0']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text(r'−$10'), findsNothing);
    final top = tester.getCenter(find.text(r'$50')).dy;
    final middle = tester.getCenter(find.text(r'$25')).dy;
    final zero = tester.getCenter(find.text(r'$0')).dy;
    expect(top, lessThan(middle));
    expect(middle, lessThan(zero));
    final refundBar = find.bySemanticsLabel(RegExp('^Dec 3,'));
    final clip = find.descendant(of: refundBar, matching: find.byType(ClipRRect));
    final baseline = find.byWidgetPredicate(
      (widget) => widget is ColoredBox && widget.color == AppTokens.borderStrong,
    );
    expect(tester.getTopLeft(clip).dy, closeTo(tester.getTopLeft(baseline).dy, .01));
    expect(tester.getSize(clip).height, closeTo(9.9, .1));
    final tooltip = find.byKey(const Key('dashboard-spending-tooltip'));
    expect(find.descendant(of: tooltip, matching: find.text(r'-$5.40')), findsOneWidget);

    await show([refund]);
    for (final label in [r'$0', r'−$5', r'−$10']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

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
           "cycle_pace":[{"mode":"all","current":{"start_date":"2026-08-01","end_date":"2026-08-24","total_cents":5678},
            "previous":{"start_date":"2026-07-01","end_date":"2026-07-24","total_cents":9000},"current_cycle_end":"2026-08-31"}],
           "card_statements":[{"payment_method_id":"amex","name":"Amex","color":"#5AD4FC","total_cents":9620,
             "start_date":"2026-08-16","end_date":"2026-09-15",
             "spent_through":"2026-08-24","top_categories":[]}]}
          ''', 200);
        }),
      );
      addTearDown(api.close);

      final dashboard = await DashboardRepository(api)
          .load(DateTime(2026, 8, 24), month: DateTime(2026, 8, 1));
      expect(dashboard.monthlySpendingCents, 5678);
      expect(dashboard.monthComparison?.previous.cents, 9000);
      expect(dashboard.statements.single.paymentMethodId, 'amex');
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

  test('Cash·Debit은 달력 월, 신용카드는 서버의 사이클로 요청한다', () async {
    final queries = <Map<String, String>>[];
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'test-token',
      client: MockClient((request) async {
        if (request.url.path == '/ledgers') {
          return http.Response('[{"id":"personal","name":"Personal"}]', 200);
        }
        if (request.url.path == '/ledgers/personal/calendar') {
          expect(request.url.queryParameters, {
            'anchor_date': '2026-08-24',
            'payment_method_id': 'credit',
          });
          return http.Response("""
            {"start_date":"2026-08-06","end_date":"2026-09-05",
             "previous_anchor_date":"2026-08-05","next_anchor_date":"2026-09-06",
             "mode":"card","payment_method_id":"credit","payment_methods":[],"cards":[],
             "days":[{"date":"2026-08-24","transactions":[],"dots":[],"income":[],
                      "closing_cards":[],"spending_cents":-200,"received_income_cents":0}]}
          """, 200);
        }
        expect(request.url.path, '/ledgers/personal/dashboard');
        queries.add(request.url.queryParameters);
        return http.Response("""
          {"payment_method_breakdown":{"total_cents":8000,"payment_methods":[]},
           "monthly_spending":{"buckets":[{"date":"2026-08-24","total_cents":1000}]},
           "yearly_spending":{"buckets":[]},"card_statements":[],
           "category_breakdown":{"categories":[{"name":"Food","amount_cents":1000}]}}
        """, 200);
      }),
    );
    addTearDown(api.close);
    final repository = DashboardRepository(api);
    for (final id in ['cash', 'debit']) {
      final period = await repository.loadPaymentPeriod(
        dashboardFixtureToday,
        method: PaymentMethod(id: id, name: id, type: 'cash-like', color: '#FFA052'),
        anchor: DateTime.utc(2026, 8),
      );
      expect(period.cycle, isNull);
      expect(period.summary.daily.single.cents, 1000);
      expect(queries.last, {
        'as_of': '2026-08-24', 'month': '2026-08-01', 'year': '2026',
        'payment_method_id': id,
      });
    }

    final period = await repository.loadPaymentPeriod(
      dashboardFixtureToday,
      method: const PaymentMethod(id: 'credit', name: 'Credit', type: 'credit', color: '#5AD4FC', closingDay: 5),
      anchor: dashboardFixtureToday,
    );
    expect(queries.last, {
      'as_of': '2026-08-24', 'payment_method_id': 'credit',
      'category_start': '2026-08-06', 'category_end': '2026-09-05',
    });
    expect(period.cycle?.previousAnchor, DateTime.utc(2026, 8, 5));
    expect(period.cycle?.nextAnchor, DateTime.utc(2026, 9, 6));
    expect(period.summary.daily, hasLength(31));
    expect(period.summary.daily.first.date, DateTime.utc(2026, 8, 6));
    expect(period.summary.daily.last.date, DateTime.utc(2026, 9, 5));
    final spending = period.summary.daily.singleWhere((day) => day.cents != 0);
    expect(spending.paymentMethods['credit']?.cents, -200);
  });
}
