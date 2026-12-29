import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/calendar/calendar.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/models/dashboard_models.dart';
import 'package:spending_tracker/data/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/dashboard/widgets/dashboard_statement_card.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/main.dart';
import 'package:spending_tracker/models/payment_method.dart';
import 'package:spending_tracker/models/user_models.dart';
import 'package:spending_tracker/navigation/wallet_changes.dart';

import 'support/calendar_fixtures.dart';

/// 실제 앱 라우터에서 회원 탭의 진입 조건을 갖춘 세션이다.
class _MemberAuth extends UnconfiguredAuthService {
  @override
  String get currentUserId => 'member';

  @override
  bool get hasCurrentUsableSession => true;

  @override
  Object get currentSessionIdentity => this;
}

class _MemberUsers extends UnconfiguredUserRepository {
  @override
  Future<UserBootstrapResult> bootstrap() async =>
      const UserBootstrapResult(userId: 'member', onboardingRequired: false);
}

/// Wallet 저장 결과를 달력과 대시보드 테스트 응답에서 공유한다.
class _Cards extends UnconfiguredPaymentMethodRepository {
  PaymentMethod? saved;
  bool fail = false;

  @override
  Future<List<PaymentMethod>> listPaymentMethods() async => [?saved];

  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) async {
    if (fail) throw Exception('offline');
    saved = PaymentMethod(id: 'new', name: name, type: 'credit', closingDay: closingDay, color: color);
  }
}

/// 저장이 완료되면 새 카드의 명세서를 반환하고 조회 횟수를 기록한다.
class _Dashboard extends DashboardRepository {
  _Dashboard(super.api, this.cards);

  final _Cards cards;
  var loads = 0;

  @override
  Future<List<PaymentMethod>> loadWallet() => cards.listPaymentMethods();

  @override
  Future<DashboardPaymentPeriod> loadPaymentPeriod(
    DateTime today, {
    required PaymentMethod method,
    required DateTime anchor,
  }) async => (summary: const DashboardSummary.empty(), cycle: null);

  @override
  Future<DashboardSummary> load(DateTime today, {DateTime? month}) async {
    loads++;
    return DashboardSummary(
      monthlySpendingCents: 0,
      statements: [
        if (cards.saved case final card?)
          DashboardStatement(
            paymentMethodId: card.id,
            name: card.name,
            color: Color(int.parse('FF${card.color.substring(1)}', radix: 16)),
            totalCents: 0,
            start: DateTime.utc(2026, 10, 1),
            end: DateTime.utc(2026, 10, card.closingDay!),
            spentThrough: DateTime.utc(2026, 10, 10),
          ),
      ],
      daily: const [],
      yearly: const [],
      paymentMethods: const [],
      categories: const [],
    );
  }

  @override
  Future<Map<DateTime, int>> loadReceivedIncome(DateTime today) async => {};
}

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });

  testWidgets('프로필에서 지출을 저장하면 유지된 홈과 대시보드가 다시 조회한다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    final oldAuth = AuthService.instance;
    final oldCalendar = CalendarAccess.instance;
    final oldDashboard = DashboardRepository.instance;
    final auth = _MemberAuth();
    final source = FakeCalendarDataSource();
    final posts = <Map<String, dynamic>>[];
    var fail = true;
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
      switch (request.url.path) {
        case '/ledgers':
          return http.Response(jsonEncode([{'id': 'personal', 'name': 'Personal'}]), 200);
        case '/categories':
          return http.Response(jsonEncode([{'id': 'dining', 'name': 'Dining'}]), 200);
        case '/ledgers/personal/income-plans':
          return http.Response('[]', 200);
        case '/ledgers/personal/transactions':
          expect(request.method, 'POST');
          posts.add(jsonDecode(request.body) as Map<String, dynamic>);
          return fail ? http.Response('{}', 500) : http.Response('{"id":"purchase"}', 201);
        default:
          return http.Response('{}', 404);
      }
    }));
    final dashboard = _Dashboard(api, _Cards());
    AuthService.instance = auth;
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: source);
    DashboardRepository.instance = dashboard;
    addTearDown(() {
      AuthService.instance = oldAuth;
      CalendarAccess.instance = oldCalendar;
      DashboardRepository.instance = oldDashboard;
      api.close();
    });
    appRouter.goNamed('home', extra: await MemberBootstrap(auth, _MemberUsers()).run());
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final nav = find.byType(AppBottomNavigation);
    await tester.tap(find.descendant(of: nav, matching: find.text('Dashboard')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: nav, matching: find.text('Profile')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-enterManually')));
    await tester.pumpAndSettle();
    expect(find.byType(ManualEntryPage), findsOneWidget);
    final calendarLoads = source.requests.length;
    final dashboardLoads = dashboard.loads;

    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chase'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payment-method-done')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('receipt-item-name-0')), 'Coffee');
    await tester.enterText(find.byKey(const Key('receipt-item-amount-0')), '1234');
    await tester.tap(find.byKey(const Key('receipt-item-category-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dining'));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('receipt-save'));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Unable to save. Please try again.'), findsOneWidget);
    expect(posts, hasLength(1));
    expect(source.requests.length, calendarLoads);
    expect(dashboard.loads, dashboardLoads);

    fail = false;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(posts, hasLength(2));
    expect(posts.last['payment_method_id'], 'chase');
    expect(posts.last['items'], [containsPair('amount_cents', 1234)]);
    expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, 4);
    expect(source.requests.length, greaterThan(calendarLoads));
    expect(dashboard.loads, dashboardLoads + 1);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in ['saved', 'visit', 'cancel', 'failure']) {
    testWidgets('Wallet 카드 추가는 저장 성공일 때만 홈과 대시보드를 갱신한다 ($scenario)', (tester) async {
      SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
      final oldAuth = AuthService.instance;
      final oldCalendar = CalendarAccess.instance;
      final oldDashboard = DashboardRepository.instance;
      final oldCards = PaymentMethodRepository.instance;
      final auth = _MemberAuth();
      final cards = _Cards();
      final source = FakeCalendarDataSource();
      source.loader = (_) async {
        final json = calendarJson();
        if (cards.saved case final card?) {
          final closingDay = card.closingDay!;
          final entry = <String, Object>{'id': card.id, 'name': card.name, 'type': card.type, 'closing_day': closingDay, 'color': card.color};
          (json['payment_methods'] as List).add(entry);
          (json['cards'] as List).add(entry);
          ((json['days'] as List)[closingDay - 1] as Map<String, dynamic>)['closing_cards'] = [entry];
        }
        return CalendarPeriod.fromJson(json);
      };
      final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
        if (request.url.path == '/categories' || request.url.path.endsWith('/income-plans')) return http.Response('[]', 200);
        return http.Response(jsonEncode([{'id': 'personal', 'name': 'Personal'}]), 200);
      }));
      final dashboard = _Dashboard(api, cards);
      AuthService.instance = auth;
      CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: source);
      DashboardRepository.instance = dashboard;
      PaymentMethodRepository.instance = cards;
      addTearDown(() {
        AuthService.instance = oldAuth;
        CalendarAccess.instance = oldCalendar;
        DashboardRepository.instance = oldDashboard;
        PaymentMethodRepository.instance = oldCards;
        api.close();
      });
      appRouter.goNamed('home', extra: await MemberBootstrap(auth, _MemberUsers()).run());
      await tester.pumpWidget(const SpendingTrackerApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      final carousel = find.byKey(const Key('dashboard-statement-carousel'));
      expect(find.text('Spent this month'), findsOneWidget);
      expect(find.text('Add a card'), findsNothing);
      expect(carousel, findsOneWidget);
      expect(tester.widget<AppPageIndicator>(find.byType(AppPageIndicator)).count, 1);
      final before = source.requests.length;
      final dashboardLoads = dashboard.loads;
      final revision = walletRevision.value;

      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      if (scenario != 'visit') {
        await tester.tap(find.text('Add to wallet'));
        await tester.pumpAndSettle();
        if (scenario == 'cancel') {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        } else {
          await tester.enterText(find.byType(TextField), 'New Card');
          await tester.pump();
          await tester.tap(find.text('12'));
          await tester.pumpAndSettle();
          final add = find.widgetWithText(AppButton, 'Add');
          await tester.scrollUntilVisible(add, 120, scrollable: find.byType(Scrollable).first);
          cards.fail = scenario == 'failure';
          await tester.tap(add);
          await tester.pumpAndSettle();
          if (cards.fail) {
            expect(find.text('Unable to save. Please try again.'), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }
        }
      }

      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('Add a card'), findsNothing);
      if (scenario == 'saved') {
        expect(tester.widget<AppPageIndicator>(find.byType(AppPageIndicator)).count, 2);
        tester.widget<PageView>(carousel).controller!.jumpToPage(1);
        await tester.pumpAndSettle();
        final card = find.byType(DashboardStatementCard);
        expect(tester.widget<DashboardStatementCard>(card).statement.name, 'New Card');
        expect(tester.getCenter(card).dx, closeTo(tester.getCenter(carousel).dx, .01));
        expect(dashboard.loads, dashboardLoads + 1);
        expect(walletRevision.value, revision + 1);
      } else {
        expect(tester.widget<AppPageIndicator>(find.byType(AppPageIndicator)).count, 1);
        expect(dashboard.loads, dashboardLoads);
        expect(walletRevision.value, revision);
      }

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      if (scenario == 'saved') {
        expect(source.requests.length, greaterThan(before));
        final day = tester.widget<Container>(find.byKey(const Key('home-day-2026-10-12')));
        final color = Color(int.parse('FF${cards.saved!.color.substring(1)}', radix: 16));
        expect((day.foregroundDecoration! as BoxDecoration).border!.top.color, color);
        await tester.tap(find.byKey(const Key('home-card-filter')));
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byKey(const Key('home-filter-option-3')), matching: find.text('New Card')), findsOneWidget);
      } else {
        expect(source.requests.length, before);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
