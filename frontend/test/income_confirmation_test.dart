import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/data/income/income_repository.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/widgets/income_confirmation_dialog.dart';

import 'support/calendar_fixtures.dart';

void main() {
  testWidgets('수입 확정 실패 후 같은 모달에서 다시 시도할 수 있다', (tester) async {
    var attempts = 0;
    final date = DateTime(2026, 11, 27);
    final plan = IncomePlan(id: 'id', type: 'paycheck', amountCents: 10000, frequency: 'monthly', expectedDate: date, displayDate: date);
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () => showDialog<bool>(context: context, builder: (_) => IncomeConfirmationDialog(plan: plan, onConfirm: () async { attempts++; if (attempts == 1) throw Exception('network'); })),
      child: const Text('Open'),
    )))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, add it'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to confirm income. Please try again.'), findsOneWidget);
    await tester.tap(find.text('Yes, add it'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Did your paycheck arrive?'), findsNothing);
  });

  testWidgets('Different amount는 예상 금액을 미리 채우고 변경된 센트를 확정한다', (tester) async {
    final date = DateTime(2026, 11, 27);
    final plan = IncomePlan(id: 'id', type: 'paycheck', amountCents: 10000, frequency: 'monthly', expectedDate: date, displayDate: date, fromName: 'Acme');
    int? savedCents;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () => showDialog<bool>(context: context, builder: (_) => IncomeConfirmationDialog(
        plan: plan,
        onConfirm: () async => fail('Expected confirmation with the actual amount'),
        onConfirmAmount: (cents) async { savedCents = cents; },
      )),
      child: const Text('Open'),
    )))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Different amount'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '100.00');
    await tester.enterText(find.byType(TextField), '123.45');
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(savedCents, 12345);
    expect(find.text('Did your paycheck arrive?'), findsNothing);
  });

  testWidgets('예정일이 지난 급여를 확인하면 원래 회차와 조정된 입금일로 확정한다', (tester) async {
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    final previous = CalendarAccess.instance;
    final now = calendarDate(DateTime.now());
    final expected = now.subtract(const Duration(days: 3));
    final display = now.subtract(const Duration(days: 4));
    Map<String, dynamic>? confirmation;
    final client = MockClient((request) async {
      if (request.url.path == '/categories') return http.Response('[]', 200);
      if (request.url.path == '/ledgers') return http.Response('[{"id":"ledger","name":"Personal"}]', 200);
      if (request.url.path == '/ledgers/ledger/income-plans' && request.method == 'GET') {
        return http.Response(jsonEncode([{'id':'salary','income_type':'paycheck','from_name':'Acme','expected_amount_cents':240000,'frequency':'biweekly','next_expected_date':calendarDateKey(expected),'adjusted_expected_date':calendarDateKey(display)}]), 200);
      }
      if (request.url.path == '/ledgers/ledger/income-plans/salary/confirm' && request.method == 'POST') {
        confirmation = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 201);
      }
      return http.Response('Not found', 404);
    });
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: client);
    final source = FakeCalendarDataSource();
    source.loader = (_) async => CalendarPeriod.fromJson(calendarJson());
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: source);
    addTearDown(() { CalendarAccess.instance = previous; api.close(); });
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Did your paycheck arrive?'), findsOneWidget);
    expect(find.text('+\$2,400.00'), findsOneWidget);
    await tester.tap(find.text('Yes, add it'));
    await tester.pumpAndSettle();
    expect(confirmation, {'expected_date': calendarDateKey(expected), 'received_at': calendarDateKey(display)});
    expect(find.text('Did your paycheck arrive?'), findsNothing);
    expect(source.requests.length, greaterThan(1));
  });
}
