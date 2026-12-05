import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/dashboard/dashboard_page.dart';
import 'package:spending_tracker/dashboard/dashboard_preview_data.dart';
import 'package:spending_tracker/dashboard/dashboard_models.dart';
import 'package:spending_tracker/dashboard/dashboard_repository.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/navigation/wallet_changes.dart';
import 'support/calendar_fixtures.dart';

/// 저장 성공 여부를 달력 응답에 반영하는 결제수단 저장소다.
class _Cards extends UnconfiguredPaymentMethodRepository {
  bool saved = false;
  bool fail = false;
  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) async {
    if (fail) throw Exception('offline');
    saved = true;
  }
}

/// 대시보드 요청을 고정 데이터로 대체한다.
class _Dashboard extends DashboardRepository {
  _Dashboard(super.api);
  @override
  Future<DashboardSummary> load(DateTime today, {DateTime? month}) async => dashboardGuestSummary(DateTime(2026, 8));
  @override
  Future<Map<DateTime, int>> loadReceivedIncome(DateTime today) async => {};
}

void main() {
  for (final scenario in ['home', 'back', 'visit', 'cancel', 'failure']) {
    testWidgets('대시보드 카드 흐름: $scenario', (tester) async {
      SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
      final oldCalendar = CalendarAccess.instance;
      final oldDashboard = DashboardRepository.instance;
      final oldCards = PaymentMethodRepository.instance;
      final cards = _Cards();
      final source = FakeCalendarDataSource();
      source.loader = (_) async {
        final json = calendarJson();
        if (cards.saved) {
          final card = {'id': 'new', 'name': 'New Card', 'type': 'credit', 'closing_day': 12, 'color': '#FF0000'};
          (json['payment_methods'] as List).add(card);
          (json['cards'] as List).add(card);
          ((json['days'] as List)[11] as Map<String, dynamic>)['closing_cards'] = [card];
        }
        return CalendarPeriod.fromJson(json);
      };
      final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
        if (request.url.path == '/categories' || request.url.path.endsWith('/income-plans')) return http.Response('[]', 200);
        return http.Response(jsonEncode([{'id': 'personal', 'name': 'Personal'}]), 200);
      }));
      CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: source);
      DashboardRepository.instance = _Dashboard(api);
      PaymentMethodRepository.instance = cards;
      addTearDown(() { CalendarAccess.instance = oldCalendar; DashboardRepository.instance = oldDashboard; PaymentMethodRepository.instance = oldCards; api.close(); });
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => HomePage(isMember: true, onDashboard: (_) => Navigator.of(context).push<Object?>(MaterialPageRoute(builder: (_) => DashboardPage(isMember: true, onHome: () {}, onProfile: () {})))))));
      await tester.pumpAndSettle();
      final before = source.requests.length;
      final revision = walletRevision.value;
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      if (scenario == 'visit') {
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(source.requests.length, before);
        expect(walletRevision.value, revision);
        return;
      }
      final carousel = find.byKey(const Key('dashboard-statement-carousel'));
      await tester.drag(carousel, const Offset(-800, 0));
      await tester.pumpAndSettle();
      await tester.drag(carousel, const Offset(-800, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a card').last);
      await tester.pumpAndSettle();
      if (scenario == 'cancel') {
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(source.requests.length, before);
        expect(walletRevision.value, revision);
        return;
      }
      await tester.enterText(find.byType(TextField).last, 'New Card');
      await tester.pump();
      await tester.tap(find.text('Add card'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('closing-day-12')));
      await tester.pump();
      await tester.ensureVisible(find.text('Save card'));
      cards.fail = scenario == 'failure';
      await tester.tap(find.text('Save card'));
      await tester.pumpAndSettle();
      if (scenario == 'failure') {
        expect(find.text('Unable to save card. Try again.'), findsOneWidget);
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(source.requests.length, before);
        expect(walletRevision.value, revision);
        return;
      }
      expect(cards.saved, isTrue);
      expect(walletRevision.value, revision + 1);
      if (scenario == 'back') { await tester.binding.handlePopRoute(); } else { await tester.tap(find.text('Home')); }
      await tester.pumpAndSettle();
      expect(source.requests.length, greaterThan(before));
      final day = tester.widget<Container>(find.byKey(const Key('home-day-2026-10-12')));
      expect((day.foregroundDecoration! as BoxDecoration).border!.top.color, const Color(0xFFFF0000));
      await tester.tap(find.byKey(const Key('home-card-filter')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('home-filter-option-3')), matching: find.text('New Card')), findsOneWidget);
    });
  }
}
