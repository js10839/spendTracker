import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:spending_tracker/main.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/home_format.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/onboarding/onboarding_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/home_fixtures.dart';

/// 인증 계정 변경을 셸 테스트에 전달한다.
class _ObservableAuth extends UnconfiguredAuthService implements AuthStateObserver {
  String? userId;
  final events = StreamController<void>.broadcast();
  @override
  String? get currentUserId => userId;
  @override
  Stream<void> get authChanges => events.stream;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appRouter.go('/', extra: const GuestHomeAccess());
  });

  testWidgets('하단 탭에서 홈과 지갑 및 프로필을 직접 전환한다', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final navigation = find.byType(AppBottomNavigation);
    final icons = find.descendant(of: navigation, matching: find.byType(AppIcon));
    expect(tester.getSize(navigation).height, 66);
    expect(tester.widgetList<AppIcon>(icons).map((icon) => icon.icon), [
      AppIconData.home4, AppIconData.signalFull, AppIconData.add1, AppIconData.wallet, AppIconData.user,
    ]);
    for (final element in icons.evaluate()) {
      expect(tester.getSize(find.byWidget(element.widget)), const Size.square(24));
    }
    final theme = Theme.of(tester.element(find.byKey(const Key('bottom-navigation-add'))));
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(theme.highlightColor, Colors.transparent);
    Future<void> selectTab(String name, int index) async {
      await tester.tap(find.descendant(of: find.byType(AppBottomNavigation), matching: find.text(name)));
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(find.byType(AppBottomNavigation)).selectedIndex, index);
    }
    await selectTab('Profile', 4);
    await selectTab('Wallet', 3);
    await selectTab('Profile', 4);
    await selectTab('Home', 0);
    await selectTab('Wallet', 3);
    await selectTab('Home', 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('온보딩에서 홈으로 진입한 뒤 탭을 전환하고 돌아와도 홈 상태를 유지한다', (tester) async {
    appRouter.go('/', extra: const OnboardingHomeTransition(GuestHomeAccess()));
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-total-amount')));
    await tester.pumpAndSettle();
    expect(find.text('Total Spending + Income'), findsOneWidget);
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Wallet'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Total Spending + Income'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('게스트에서 계정이 바뀌면 유지된 탭을 폐기한다', (tester) async {
    final original = AuthService.instance;
    final auth = _ObservableAuth();
    AuthService.instance = auth;
    addTearDown(() async { AuthService.instance = original; await auth.events.close(); });
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallet'));
    await tester.pumpAndSettle();
    auth.userId = 'another-user';
    auth.events.add(null);
    await tester.pump();
    await tester.pump();
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/splash');
  });

  testWidgets('게스트 홈은 오늘의 빈 요약을 렌더링하고 게스트 추가 안내를 먼저 연다', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final summary = find.byKey(const Key('home-day-summary'));
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    expect(find.descendant(of: summary, matching: find.text('${homeMonths[now.month - 1]} ${now.day}')), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text(r'$0')), findsOneWidget);
    expect(find.text('0 payment methods · 0 items'), findsOneWidget);
    expect(find.text('Target'), findsNothing);
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-enterManually')));
    await tester.pumpAndSettle();
    expect(find.text('Create an account to save'), findsOneWidget);
    expect(find.byKey(const Key('manual-entry-page')), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('What’s your email'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 헤더 금액은 지출, 순금액, 수입 순으로 전환되고 필터 범위를 유지한다.
  testWidgets('홈 헤더 금액 전환과 결제수단별 수입', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    final amount = find.byKey(const Key('home-total-amount'));
    expect(find.descendant(of: amount, matching: find.text('\$812.45')), findsOneWidget);
    final indicator = find.byType(AppPageIndicator);
    expect(tester.widget<AppPageIndicator>(indicator).activeIndex, 0);
    expect(tester.widget<AppPageIndicator>(indicator).color, AppTokens.textInverse);
    expect(tester.getSize(find.byKey(const ValueKey('page-indicator-dot-0'))), const Size(7, 7));
    expect(tester.getSize(find.byKey(const ValueKey('page-indicator-dot-1'))), const Size(6, 6));
    expect((tester.widget<Container>(find.byKey(const ValueKey('page-indicator-dot-1'))).decoration! as BoxDecoration).color, AppTokens.textInverse.withValues(alpha: .45));
    await tester.tap(indicator);
    await tester.pump();
    expect(tester.widget<AppPageIndicator>(indicator).activeIndex, 0);
    await tester.tap(amount);
    await tester.pump();
    expect(tester.widget<AppPageIndicator>(indicator).activeIndex, 1);
    expect(find.text('Total Spending + Income'), findsOneWidget);
    expect(find.text('-\$45.00'), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, Colors.black);
    await tester.tap(amount);
    await tester.pump();
    expect(tester.widget<AppPageIndicator>(indicator).activeIndex, 2);
    expect(tester.widget<AppPageIndicator>(indicator).color, AppTokens.textPrimary);
    expect(find.text('Total Income'), findsOneWidget);
    expect(find.text('\$767.45'), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppPalette.lime600);
    await tester.tap(amount);
    await tester.pump();
    expect(tester.widget<AppPageIndicator>(indicator).activeIndex, 0);
    expect(find.descendant(of: amount, matching: find.text('\$812.45')), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-card-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-filter-option-1')));
    await tester.ensureVisible(find.byKey(const Key('home-filter-show')));
    await tester.tap(find.byKey(const Key('home-filter-show')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: amount, matching: find.text('\$482.30')), findsOneWidget);
    await tester.tap(amount);
    await tester.pump();
    expect(find.text('-\$482.30'), findsOneWidget);
    await tester.tap(amount);
    await tester.pump();
    expect(find.descendant(of: amount, matching: find.text('\$0.00')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 작은 화면에서도 헤더 표시 점과 토글이 겹치지 않는다.
  testWidgets('홈 헤더 표시 점은 좁은 화면에 맞게 배치된다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-total-amount')));
    await tester.pump();
    expect(tester.getRect(find.byType(AppPageIndicator)).right, lessThanOrEqualTo(tester.getRect(find.byType(AppSegmentedControl)).left));
    expect(tester.takeException(), isNull);
  });

  // 달력의 수평 이동은 기간을 바꾸고 수직 이동은 홈을 스크롤한다.
  testWidgets('달력에서 좌우 전환과 세로 스크롤을 함께 사용한다', (tester) async {
    tester.view.physicalSize = const Size(402, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month + 1);
    final pager = find.byType(AppCalendarPager);
    await tester.timedDrag(pager, const Offset(-250, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('${homeMonths[next.month - 1]} ${next.year}'), findsOneWidget);
    await tester.timedDrag(pager, const Offset(250, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('${homeMonths[now.month - 1]} ${now.year}'), findsOneWidget);
    final before = tester.getTopLeft(pager).dy;
    await tester.drag(pager, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(pager).dy, lessThan(before));
    expect(find.text('${homeMonths[now.month - 1]} ${now.year}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 첫 진입 안내는 터치할 때까지 유지되고 닫은 후에는 다시 나타나지 않는다.
  testWidgets('하단 안전 영역이 바뀌어도 추가 버튼과 안내의 간격은 같다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    final offsets = <double>[];
    for (final inset in [0.0, 34.0]) {
      tester.view.padding = FakeViewPadding(bottom: inset);
      await tester.pumpWidget(const MaterialApp(home: HomePage()));
      await tester.pumpAndSettle();
      offsets.add(tester.getTopLeft(find.byKey(const Key('bottom-navigation-add'))).dy - tester.getBottomRight(find.byKey(const Key('home-add-tooltip'))).dy);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(offsets[0], closeTo(offsets[1], 0.01));
  });

  testWidgets('홈 첫 진입 추가 버튼 안내', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pump();

    final tooltip = find.byKey(const Key('home-add-tooltip'));
    expect(tooltip, findsOneWidget);
    expect(find.text("Enter today's spending"), findsOneWidget);
    expect(
      tester.getSize(
        find.descendant(of: tooltip, matching: find.byType(SvgPicture)),
      ),
      const Size(22, 15),
    );
    expect(
      tester.getBottomRight(tooltip).dy,
      lessThan(tester.getBottomRight(find.byType(AppBottomNavigation)).dy),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(tooltip, findsOneWidget);
    await tester.tap(find.byKey(const Key('home-total-amount')));
    await tester.pump();
    expect(tooltip, findsNothing);
    expect(find.text('Total Spending + Income'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pump();
    expect(tooltip, findsNothing);
  });

  testWidgets('안내를 닫기 전 재진입하면 다시 표시하고 추가 버튼으로 닫는다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    final tooltip = find.byKey(const Key('home-add-tooltip'));
    expect(tooltip, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    expect(tooltip, findsOneWidget);
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    expect(tooltip, findsNothing);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('home_add_tooltip_seen'), isTrue);
  });

  testWidgets('회원 검색 품목을 눌러도 검색을 유지하고 해당 거래를 펼친다', (tester) async {
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('home-search-item-24-0-0')), 200, scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-search-item-24-0-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-merchant-0-Target')), findsOneWidget);
    expect(find.byKey(const Key('home-item-24-0-0')), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Groceries');
    await tester.ensureVisible(find.text('1 days with “Groceries”', skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text('1 days with “Groceries”'), findsOneWidget);
  });

  testWidgets('홈 기본 화면의 간격과 빈 요약 카드 표시', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final filterBottom = tester.getBottomRight(find.byKey(const Key('home-card-filter'))).dy;
    final sheetTop = tester.getTopLeft(find.byKey(const Key('home-calendar-sheet'))).dy;
    expect(sheetTop - filterBottom, 18);
    final summary = find.byKey(const Key('home-day-summary'));
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    expect(summary.hitTestable(), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('0 payment methods · 0 items')), findsOneWidget);
    expect(find.text('Closing day'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('일별 카드가 펼쳐지는 동안 달력 스크롤이 함께 이동한다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    final list = tester.widget<ListView>(find.byType(ListView).first);
    final controller = list.controller!;
    final summary = find.byKey(const Key('home-day-summary'));
    final viewport = find.byKey(const Key('home-calendar-sheet'));
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    final before = controller.offset;
    await tester.tap(summary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.offset, greaterThan(before));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(viewport).dy - tester.getBottomLeft(summary).dy, closeTo(12, .1));

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.drag(viewport, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(controller.position.maxScrollExtent, .1));
    expect(tester.getBottomLeft(viewport).dy - tester.getBottomLeft(summary).dy, closeTo(12, .1));
  });

  testWidgets('화면 아래에서 거래를 펼치면 품목과 메모를 따라 스크롤한다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    final summary = find.byKey(const Key('home-day-summary'));
    await tester.ensureVisible(summary);
    await tester.pumpAndSettle();
    await tester.tap(summary);
    await tester.pumpAndSettle();

    final viewport = find.byKey(const Key('home-calendar-sheet'));
    final controller = tester.widget<ListView>(find.byType(ListView).first).controller!;
    final shell = find.byKey(const Key('home-merchant-2-Shell'));
    await Scrollable.ensureVisible(tester.element(shell), alignment: .98);
    await tester.pumpAndSettle();
    final before = controller.offset;
    await tester.tap(shell);
    await tester.pump();
    expect(find.text('Gas'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 125));
    expect(controller.offset, greaterThan(before));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(viewport).dy - tester.getBottomLeft(summary).dy, closeTo(12, .1));
    expect(tester.getTopLeft(shell).dy, greaterThanOrEqualTo(tester.getTopLeft(viewport).dy));

    final target = find.byKey(const Key('home-merchant-0-Target'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    final visibleBefore = controller.offset;
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(visibleBefore, .1));
  });

  // 날짜 카드의 첫 전개는 가게·메모만, 가게 전개는 품목·카테고리까지 보여준다.
  testWidgets('홈 일별 거래 카드의 두 단계 전개', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aug 24'));
    await tester.pumpAndSettle();
    final detail = find.byKey(const Key('home-day-summary'));
    expect(
      find.descendant(of: detail, matching: find.text('Aug 24')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('Target')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('Sweetgreen')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('Shell')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: detail,
        matching: find.text(HomeFixtureData.initialNote),
      ),
      findsNothing,
    );
    expect(find.text('Groceries'), findsNothing);
    final decoration =
        tester.widget<Container>(detail).decoration as BoxDecoration;
    expect(decoration.color, AppTokens.background);
    expect((decoration.border as Border).top.color, AppTokens.borderSubtle);
    expect(
      tester.widget<Container>(detail).padding,
      const EdgeInsets.all(20),
    );
    expect(tester.widget<Container>(detail).clipBehavior, Clip.antiAlias);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('home-day-detail-count')))
          .style!
          .fontWeight,
      FontWeight.w400,
    );
    expect(
      tester.widget<Text>(find.text('Chase · 4 items')).style!.fontWeight,
      FontWeight.w400,
    );
    expect(
      tester.getSize(find.byKey(const Key('home-day-detail-chevron'))),
      const Size(26, 26),
    );
    final dayChevron = find.descendant(
      of: find.byKey(const Key('home-day-detail-chevron')),
      matching: find.byType(AppIcon),
    );
    expect(tester.widget<AppIcon>(dayChevron).icon, AppIconData.chevronDown);
    expect(tester.getSize(dayChevron), const Size.square(24));
    expect(
      tester.getTopLeft(find.byKey(const Key('home-day-divider-0-Target'))).dy -
          tester
              .getBottomRight(find.byKey(const Key('home-day-detail-toggle')))
              .dy,
      10,
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('home-merchant-0-Target'))).dy -
          tester
              .getBottomRight(
                find.byKey(const Key('home-day-divider-0-Target')),
              )
              .dy,
      10,
    );
    expect(find.byKey(const Key('home-day-method-bar')), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('home-merchant-icon-0-Target'))),
      const Size(34, 34),
    );

    await tester.ensureVisible(find.byKey(const Key('home-merchant-0-Target')));
    await tester.tap(find.byKey(const Key('home-merchant-0-Target')));
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text(HomeFixtureData.initialNote), findsOneWidget);
    expect(find.text('Home supplies'), findsOneWidget);
    final detailRight = tester.getBottomRight(detail).dx;
    expect(
      detailRight -
          tester
              .getBottomRight(
                find.byKey(const Key('home-item-amount-24-0-0')),
              )
              .dx,
      57,
    );
    expect(
      tester
          .getBottomRight(find.byKey(const Key('home-item-amount-24-0-0')))
          .dx,
      tester
          .getBottomRight(
            find.byKey(const Key('home-item-amount-24-0-1')),
          )
          .dx,
    );
    expect(find.text('Food'), findsWidgets);
    expect(find.byType(AppCategoryIcon), findsWidgets);
    expect(
      tester.getSize(find.byType(AppCategoryIcon).first),
      const Size(16, 16),
    );
    expect(find.text('Harvest bowl'), findsNothing);
    expect(find.byKey(const Key('home-day-expand-all')), findsNothing);
    expect(find.text('Expand All'), findsNothing);
    final dayToggle = find.byKey(const Key('home-day-detail-toggle'));
    await tester.ensureVisible(dayToggle);
    await tester.tap(dayToggle);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-day-summary')));
    await tester.pumpAndSettle();
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('Groceries'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // 같은 날짜에 이름이 같은 예시 거래가 여러 개 있어도 상세 카드를 표시한다.
  testWidgets('동일한 거래명으로 일별 거래 카드 전개', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-day-2026-8-4')));
    await tester.pumpAndSettle();

    expect(find.text('Aug 4'), findsOneWidget);
    expect(find.text('Expense'), findsNWidgets(2));
    expect(find.byKey(const Key('home-day-divider-0-Expense')), findsOneWidget);
    expect(find.byKey(const Key('home-day-divider-1-Expense')), findsOneWidget);
    final first = find.byKey(const Key('home-merchant-group-0'));
    final second = find.byKey(const Key('home-merchant-group-1'));
    final firstItem = find.byKey(const Key('home-item-4-0-0'));
    final secondItem = find.byKey(const Key('home-item-4-1-0'));
    await tester.ensureVisible(
      find.byKey(const Key('home-merchant-0-Expense')),
    );
    await tester.tap(find.byKey(const Key('home-merchant-0-Expense')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: first, matching: firstItem), findsOneWidget);
    expect(find.descendant(of: second, matching: secondItem), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('home-merchant-chevron-0'))),
      const Size(16, 16),
    );
    expect(find.byKey(const Key('home-day-collapse-all')), findsNothing);
    final addNote = tester.widget<Text>(find.text('+ Add note'));
    expect(addNote.style!.fontSize, 14);
    expect(addNote.style!.fontWeight, FontWeight.w600);
    expect(addNote.style!.color, AppPalette.purple500);

    await tester.drag(
      find.byKey(const Key('home-calendar-sheet')),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-merchant-1-Expense')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: first, matching: firstItem), findsOneWidget);
    expect(find.descendant(of: second, matching: secondItem), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-merchant-0-Expense')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: first, matching: firstItem), findsNothing);
    expect(find.descendant(of: second, matching: secondItem), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('home-calendar-sheet')),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-merchant-1-Expense')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: first, matching: firstItem), findsNothing);
    expect(find.descendant(of: second, matching: secondItem), findsNothing);
    expect(find.byKey(const Key('home-day-collapse-all')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // 폭이 작은 기기에서도 품목과 카테고리 배지가 가로로 넘치지 않는다.
  testWidgets('작은 화면의 일별 품목 전개', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('home-calendar-sheet')),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-day-summary')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('home-merchant-0-Target')));
    await tester.tap(find.byKey(const Key('home-merchant-0-Target')));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('home-item-24-0-1'));
    final name = find.descendant(of: row, matching: find.text('Home supplies'));
    final category = find.descendant(of: row, matching: find.text('Living'));
    final badge = find.ancestor(of: category, matching: find.byType(Container)).first;
    final amount = find.byKey(const Key('home-item-amount-24-0-1'));
    expect(tester.widget<Text>(name).overflow, TextOverflow.ellipsis);
    expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isTrue);
    expect(tester.getRect(badge).left - tester.getRect(name).right, closeTo(6, .01));
    expect(tester.getRect(amount).left - tester.getRect(badge).right, greaterThanOrEqualTo(AppSpacing.md - .01));
    expect(tester.getCenter(amount).dy, closeTo(tester.getCenter(badge).dy, .01));
    final detail = find.byKey(const Key('home-day-summary'));
    expect(
      tester.getBottomRight(detail).dx - tester.getBottomRight(amount).dx,
      57,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('회원 홈에서 카드 필터가 달력, 헤더, 거래를 같은 결제수단으로 표시한다', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    final filter = find.byKey(const Key('home-card-filter'));
    final summary = find.byKey(const Key('home-day-summary'));
    for (final (index, name, total, merchant, color) in [
      (1, 'Chase', r'$482.30', 'Target', AppPalette.accentBlue),
      (2, 'Amex', r'$194.15', 'Sweetgreen', AppPalette.accentSky),
      (3, 'Cash', r'$80.00', null, AppTokens.brandPurple),
    ]) {
      await tester.tap(filter);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('home-filter-option-$index')));
      final show = find.byKey(const Key('home-filter-show'));
      await tester.ensureVisible(show);
      await tester.pumpAndSettle();
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(find.descendant(of: filter, matching: find.text(name)), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('home-total-amount')), matching: find.text(total)), findsOneWidget);
      if (merchant != null) {
        expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, color);
      }
      await tester.ensureVisible(summary);
      await tester.pumpAndSettle();
      if (merchant == null) {
        expect(find.text('0 payment methods · 0 items'), findsOneWidget);
        expect(find.text('Closing day'), findsNothing);
      } else {
        await tester.tap(summary);
        await tester.pumpAndSettle();
        expect(find.text(merchant), findsOneWidget);
        expect(find.text(merchant == 'Target' ? 'Sweetgreen' : 'Target'), findsNothing);
        expect(find.text('Closing day'), findsOneWidget);
      }
    }
    expect(tester.takeException(), isNull);
  });

  // All 필터 시트는 선택 행과 헤더 버튼을 강조하고 Show 전에는 홈 선택을 바꾸지 않는다.
  testWidgets('홈 All 필터 시트 강조와 선택 유지', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.tap(find.byKey(const Key('home-card-filter')));
    await tester.pumpAndSettle();

    final highlight = find.byKey(const Key('home-filter-highlight'));
    final allOption = find.byKey(const Key('home-filter-option-0'));
    expect(find.byKey(const Key('home-filter-sheet')), findsOneWidget);
    expect(
      tester.getTopLeft(highlight),
      tester.getTopLeft(find.byKey(const Key('home-card-filter'))),
    );
    expect(tester.widget<Material>(highlight).color, AppTokens.brandLime);
    expect(tester.widget<Material>(allOption).color, AppTokens.surface);
    expect(find.text('Show spending for'), findsOneWidget);
    expect(
      find.text(
        'Cards follow their own cycle ·\nAll and cash use the calendar month',
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('home-filter-sheet'))).dy,
      greaterThan(tester.getBottomRight(highlight).dy),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(allOption);
    await tester.tap(find.byKey(const Key('home-filter-show')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-filter-sheet')), findsNothing);
    expect(find.byKey(const Key('home-filter-highlight')), findsNothing);
    expect(find.text('All'), findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.purple500,
    );
    expect(tester.takeException(), isNull);
  });

  // 월 시트는 헤더 캡슐을 강조하고 Done 이후에만 미래 월을 적용한다.
  testWidgets('홈 월 선택 시트와 미래 월 이동', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.tap(find.byKey(const Key('home-month-switcher')));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final year = now.year;
    final highlight = find.byKey(const Key('home-month-highlight'));
    final switcher = find.byKey(const Key('home-month-switcher'));
    final monthSheet = find.byKey(const Key('home-month-sheet'));
    expect(monthSheet, findsOneWidget);
    expect(tester.getSize(highlight), tester.getSize(switcher));
    expect(tester.getTopLeft(highlight), tester.getTopLeft(switcher));
    final highlightedText = find.descendant(
      of: highlight,
      matching: find.text('${homeMonths[now.month - 1]} $year'),
    );
    final normalText = find.descendant(
      of: switcher,
      matching: find.text('${homeMonths[now.month - 1]} $year'),
    );
    expect(tester.getTopLeft(highlightedText), tester.getTopLeft(normalText));
    expect(
      tester.widget<Text>(highlightedText).style!.fontSize,
      tester.widget<Text>(normalText).style!.fontSize,
    );
    expect(
      tester.widget<Container>(highlight).decoration,
      isA<BoxDecoration>().having(
        (value) => value.color,
        'color',
        AppTokens.background,
      ),
    );
    expect(
      tester.getTopLeft(monthSheet).dy,
      greaterThan(tester.getBottomRight(highlight).dy),
    );
    expect(
      tester.widget<Material>(find.byKey(Key('home-month-${now.month}'))).color,
      AppTokens.brandPurple,
    );

    await tester.tap(find.byKey(const Key('home-month-9')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Material>(find.byKey(const Key('home-month-9'))).color,
      AppTokens.brandPurple,
    );
    await tester.tap(find.byKey(const Key('home-month-done')));
    await tester.pumpAndSettle();
    expect(find.text('Sep $year'), findsOneWidget);
    expect(highlight, findsNothing);

    await tester.tap(find.byKey(const Key('home-month-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-year-next')));
    await tester.pumpAndSettle();
    expect(find.text('${year + 1}'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-month-12')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-month-done')));
    await tester.pumpAndSettle();
    expect(find.text('Dec ${year + 1}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 작은 기기에서는 월 그리드를 스크롤해 Done까지 접근할 수 있다.
  testWidgets('작은 화면의 월 선택 시트', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.tap(find.byKey(const Key('home-month-switcher')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-month-sheet')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('home-month-done')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  // Simple 전환 시 특수 날짜 금액과 마감일 범례만 남고 거래 카드가 한 줄로 바뀐다.
  testWidgets('회원 홈 Simple과 Detail 전환', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    final day = find.byKey(const Key('home-day-2026-8-24'));
    final width = tester.getSize(day).width;
    final summary = find.byKey(const Key('home-day-summary'));
    final dailyAmount = find.descendant(of: day, matching: find.text(r'$812.45'));
    expect(dailyAmount, findsOneWidget);
    await tester.tap(find.text('Simple'));
    await tester.pumpAndSettle();
    expect(tester.getSize(day).width, closeTo(width, .01));
    expect(dailyAmount, findsNothing);
    expect(find.descendant(of: summary, matching: find.text('Chase')), findsNothing);
    await tester.tap(find.text('Detail'));
    await tester.pumpAndSettle();
    expect(dailyAmount, findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('Chase')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 좁은 화면에서도 Simple 범례와 한 줄 요약 카드가 가로로 넘치지 않는다.
  testWidgets('작은 화면의 홈 Simple 표시', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.tap(find.text('Simple'));
    await tester.pumpAndSettle();

    expect(
      find.text('Closing day'),
      findsNothing,
    );
    expect(find.byKey(const Key('home-day-summary')), findsOneWidget);
    expect(find.text('0 payment methods · 0 items'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 검색 중에도 달력이 남고 취소하면 월 선택 헤더가 복원되는지 확인한다.
  testWidgets('홈 검색을 열고 취소한다', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final calendarTop = tester.getTopLeft(find.byType(AppMonthCalendar)).dy;
    final calendarBottom = tester
        .getBottomRight(find.byKey(const Key('home-calendar-sheet')))
        .dy;
    final navigationTop = tester
        .getTopLeft(find.byType(AppBottomNavigation))
        .dy;
    final controlTop = tester
        .getTopLeft(find.byKey(const Key('home-month-switcher')))
        .dy;
    await tester.tap(find.byKey(const Key('home-search-button')));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('SUN'), findsOneWidget);
    expect(find.byKey(const Key('home-day-summary')), findsOneWidget);
    expect(find.text('${homeMonths[now.month - 1]} ${now.year}'), findsNothing);
    expect(tester.getTopLeft(find.byType(AppMonthCalendar)).dy, calendarTop);
    expect(
      tester.getTopLeft(find.byKey(const Key('home-search-field'))).dy,
      controlTop,
    );

    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.pumpAndSettle();
    expect(find.text('0 days with “Groceries”'), findsOneWidget);
    expect(find.byKey(const Key('home-day-summary')), findsNothing);
    expect(find.text('No results'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(AppMonthCalendar)).dy, calendarTop);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-day-summary')), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Spent this month'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    final keyboardBackdrop = find.byKey(
      const Key('home-search-keyboard-backdrop'),
    );
    expect(tester.getSize(keyboardBackdrop).height, 300);
    expect(
      tester.widget<ColoredBox>(keyboardBackdrop).color,
      AppTokens.background,
    );
    expect(find.byType(AppBottomNavigation), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(AppBottomNavigation)).dy,
      navigationTop,
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppTokens.brandPurple,
    );
    expect(
      tester.getBottomRight(find.byKey(const Key('home-calendar-sheet'))).dy,
      calendarBottom,
    );
    expect(tester.getTopLeft(find.byType(AppMonthCalendar)).dy, calendarTop);
    expect(
      tester.getTopLeft(find.byKey(const Key('home-search-field'))).dy,
      controlTop,
    );
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(keyboardBackdrop, findsNothing);
    expect(find.byType(AppBottomNavigation), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(AppBottomNavigation)).dy,
      navigationTop,
    );

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('${homeMonths[now.month - 1]} ${now.year}'), findsOneWidget);
    expect(find.text('SUN'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
