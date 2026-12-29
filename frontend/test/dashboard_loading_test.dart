import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/dashboard/dashboard_analytics.dart';
import 'package:spending_tracker/dashboard/dashboard_page.dart';
import 'package:spending_tracker/models/dashboard_models.dart';
import 'package:spending_tracker/dashboard/widgets/dashboard_analytics_skeleton.dart';
import 'package:spending_tracker/data/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/design_system/bottom_navigation.dart';
import 'package:spending_tracker/models/payment_method.dart';
import 'package:spending_tracker/design_system/components.dart' show AppButton;

import 'support/dashboard_fixtures.dart';

/// 기간별 응답을 지연시켜 로딩과 재조회 화면을 검증한다.
class _DashboardRequests extends DashboardRepository {
  _DashboardRequests(super.api);

  final months = <Completer<DashboardSummary>>[];
  final periods = <String, Completer<DashboardPaymentPeriod>>{};

  @override
  Future<DashboardSummary> load(DateTime today, {DateTime? month}) {
    final request = Completer<DashboardSummary>();
    months.add(request);
    return request.future;
  }

  @override
  Future<List<PaymentMethod>> loadWallet() async => dashboardFixtureMethods();

  @override
  Future<DashboardPaymentPeriod> loadPaymentPeriod(
    DateTime today, {
    required PaymentMethod method,
    required DateTime anchor,
  }) => (periods[method.id] = Completer<DashboardPaymentPeriod>()).future;

  @override
  Future<Map<DateTime, int>> loadReceivedIncome(DateTime today) async => {};
}

/// 회원 화면에서 실제 API 대신 원하는 시점에 응답하는 저장소를 사용한다.
Future<_DashboardRequests> _mountDashboard(
  WidgetTester tester,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final savedRepository = DashboardRepository.instance;
  final api = ApiClient(
    baseUrl: Uri.parse('https://example.com'),
    accessToken: () => 'test-token',
  );
  final requests = _DashboardRequests(api);
  DashboardRepository.instance = requests;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    DashboardRepository.instance = savedRepository;
    api.close();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: DashboardPage(isMember: true, referenceDate: dashboardFixtureToday),
    ),
  );
  return requests;
}

void main() {
  final august = DateTime.utc(2026, 8);
  final initial = dashboardFixtureSummary(august);
  final analytics = find.byType(DashboardAnalytics);
  final skeleton = find.byType(DashboardAnalyticsSkeleton);

  for (final size in [const Size(320, 700), const Size(402, 874)]) {
    testWidgets('첫 로딩은 네 블록과 네비게이션을 표시한다 ($size)', (tester) async {
      final requests = await _mountDashboard(tester, size);
      final carouselPlaceholder = find.byKey(
        const Key('dashboard-statement-skeleton'),
      );
      final spendingPlaceholder = find.byKey(
        const Key('dashboard-spending-skeleton'),
      );
      expect(find.byKey(const Key('dashboard-total-skeleton')), findsOneWidget);
      expect(
        find.byKey(const Key('dashboard-by-card-skeleton')),
        findsOneWidget,
      );
      expect(find.byTooltip('Previous month'), findsOneWidget);
      expect(find.byType(AppBottomNavigation), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(analytics, findsNothing);
      expect(find.text('Category breakdown'), findsNothing);
      expect(find.text('Income vs. spending'), findsNothing);

      final carouselSize = tester.getSize(carouselPlaceholder);
      final spendingSize = tester.getSize(spendingPlaceholder);
      final viewportFraction = tester
          .widget<PageView>(carouselPlaceholder)
          .controller!
          .viewportFraction;
      requests.months.single.complete(initial);
      await tester.pumpAndSettle();

      final carousel = find.byKey(const Key('dashboard-statement-carousel'));
      expect(tester.getSize(carousel), carouselSize);
      expect(
        tester.widget<PageView>(carousel).controller!.viewportFraction,
        viewportFraction,
      );
      expect(
        tester.getSize(find.byKey(const Key('dashboard-spending-card'))),
        spendingSize,
      );
      expect(skeleton, findsNothing);
      expect(find.text('Category breakdown'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('같은 결제수단의 월 재조회 동안 이전 대시보드가 흐리게 유지된다', (tester) async {
    final requests = await _mountDashboard(tester, const Size(402, 874));
    requests.months.single.completeError(StateError('Dashboard unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load the dashboard.'), findsOneWidget);
    expect(analytics, findsNothing);
    final retry = find.widgetWithText(AppButton, 'Try again');
    await tester.tap(retry);
    requests.months.last.complete(initial);
    await tester.pumpAndSettle();
    final originalMonth = tester.widget<DashboardAnalytics>(analytics).month;
    final opacity = find
        .ancestor(of: analytics, matching: find.byType(AnimatedOpacity))
        .first;
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    final previousView = tester.widget<DashboardAnalytics>(analytics);
    expect(previousView.month, originalMonth);
    expect(previousView.summary, same(initial));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, lessThan(1));
    expect(find.text('By card'), findsOneWidget);
    expect(find.text('Category breakdown'), findsOneWidget);
    expect(find.text('Income vs. spending'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(skeleton, findsNothing);

    final previous = dashboardFixtureSummary(DateTime.utc(2026, 7));
    requests.months.last.complete(previous);
    await tester.pumpAndSettle();
    final updatedView = tester.widget<DashboardAnalytics>(analytics);
    expect(
      updatedView.month,
      DateTime.utc(originalMonth.year, originalMonth.month - 1),
    );
    expect(updatedView.summary, same(previous));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);

    expect(tester.takeException(), isNull);
  });

  testWidgets('빠르게 카드를 넘겨도 늦게 도착한 이전 카드 집계는 표시하지 않는다', (tester) async {
    final requests = await _mountDashboard(tester, const Size(402, 874));
    requests.months.single.complete(initial);
    await tester.pumpAndSettle();
    final carousel = find.byKey(const Key('dashboard-statement-carousel'));
    final controller = tester.widget<PageView>(carousel).controller!;
    final methods = dashboardFixtureMethods();

    controller.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(analytics, findsNothing);
    expect(skeleton, findsOneWidget);
    expect(find.text('By card'), findsNothing);
    controller.jumpToPage(2);
    await tester.pumpAndSettle();

    final newer = dashboardFixturePaymentPeriod(methods[1], dashboardFixtureToday);
    requests.periods[methods[1].id]!.complete(newer);
    await tester.pumpAndSettle();
    expect(tester.widget<DashboardAnalytics>(analytics).summary, same(newer.summary));
    expect(find.text('Cycle 8/16 – 9/15'), findsOneWidget);

    final older = dashboardFixturePaymentPeriod(methods[0], dashboardFixtureToday);
    requests.periods[methods[0].id]!.complete(older);
    await tester.pumpAndSettle();
    expect(tester.widget<DashboardAnalytics>(analytics).summary, same(newer.summary));
    expect(find.text('Cycle 8/6 – 9/5'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
