import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/calendar/calendar_dates.dart';
import 'package:spending_tracker/calendar/http_calendar_data_source.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/design_system/color_picker.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/wallet/wallet_page.dart';

import 'support/calendar_fixtures.dart';

void main() {
  testWidgets('지갑은 추가 순서를 유지하며 신용카드와 현금성 수단을 구분한다', (tester) async {
    final original = PaymentMethodRepository.instance;
    PaymentMethodRepository.instance = _OrderedWalletRepository();
    addTearDown(() => PaymentMethodRepository.instance = original);
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Free · 2 / 2 credit cards'), findsOneWidget);
    final positions = ['First credit', 'Second credit', 'Debit', 'Cash'].map((name) => tester.getTopLeft(find.text(name)).dy).toList();
    expect(positions, orderedEquals([...positions]..sort()));
  });

  testWidgets('회원 카드 편집은 유형을 고정하고 저장된 마감일의 사이클을 조회한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = PaymentMethodRepository.instance;
    final oldCalendar = CalendarAccess.instance;
    final repository = _WalletRepository();
    final cycleRequests = <Uri>[];
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/ledgers':
          return http.Response('[{"id":"ledger","name":"Personal"}]', 200);
        case '/ledgers/ledger/income-plans':
          return http.Response('[]', 200);
        case '/ledgers/ledger/calendar':
          cycleRequests.add(request.url);
          if (cycleRequests.length == 1) return http.Response('{}', 503);
          final closingDay = repository.method.closingDay;
          final period = closingDay == 5
              ? calendarJson(start: '2026-11-06', end: '2026-12-05', card: 'id')
              : calendarJson(start: '2026-11-20', end: '2026-12-19', card: 'id');
          return http.Response(jsonEncode(period), 200);
        default:
          return http.Response('{}', 404);
      }
    });
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: client);
    PaymentMethodRepository.instance = repository;
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: HttpCalendarDataSource(api));
    addTearDown(() {
      PaymentMethodRepository.instance = original;
      CalendarAccess.instance = oldCalendar;
      api.close();
      client.close();
    });
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(cycleRequests, isEmpty);
    await tester.tap(find.text('Chase'));
    await tester.pumpAndSettle();
    expect(find.text('Edit a card'), findsOneWidget);
    final typeToggle = find.byType(AppSegmentedControl);
    await tester.tap(find.text('Debit · Cash-like'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedControl>(typeToggle).selectedIndex, 0);
    expect(find.text("Can't edit card type"), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Updated Chase');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final retry = find.widgetWithText(TextButton, 'Try again');
    await tester.scrollUntilVisible(retry, 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Nov 6 – Dec 5'), findsOneWidget);
    await tester.ensureVisible(find.text('19'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('19'));
    await tester.pumpAndSettle();
    expect(cycleRequests, hasLength(2));
    final saveButton = find.widgetWithText(AppButton, 'Save');
    await tester.scrollUntilVisible(saveButton, 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.ancestor(of: saveButton, matching: find.byType(ListView)), findsOneWidget);
    expect(tester.getRect(saveButton).top - tester.getRect(find.byType(AppColorPicker)).bottom, 16);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(repository.savedName, 'Updated Chase');
    expect(repository.method.closingDay, 19);
    expect(repository.listCount, 2);

    await tester.tap(find.text('Updated Chase'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Nov 20 – Dec 19'), 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Nov 20 – Dec 19'), findsOneWidget);
    expect(cycleRequests, hasLength(3));
    for (final uri in cycleRequests) {
      expect(uri.queryParameters, {
        'payment_method_id': 'id',
        'anchor_date': calendarDateKey(DateTime.now()),
      });
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('게스트 지갑에 예시 결제수단을 보여주고 새 현금성 수단을 추가한다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: WalletPage(isMember: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chase Sapphire'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    await tester.tap(find.text('Add to wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Debit · Cash-like'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My debit');
    final addButton = find.widgetWithText(AppButton, 'Add');
    expect(find.ancestor(of: addButton, matching: find.byType(ListView)), findsNothing);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(find.text('My debit'), findsOneWidget);
    expect(tester.getTopLeft(find.text('My debit', skipOffstage: false)).dy, lessThan(tester.getTopLeft(find.text('Cash', skipOffstage: false)).dy));
  });
}

class _OrderedWalletRepository extends _WalletRepository {
  @override
  Future<List<PaymentMethod>> listPaymentMethods() async => const [
    PaymentMethod(id: 'cash', name: 'Cash', type: 'cash-like', color: '#FCA05A'),
    PaymentMethod(id: 'first', name: 'First credit', type: 'credit', closingDay: 5, color: '#5A8BFC'),
    PaymentMethod(id: 'debit', name: 'Debit', type: 'cash-like', color: '#FC5B9C'),
    PaymentMethod(id: 'second', name: 'Second credit', type: 'credit', closingDay: 15, color: '#5AD4FC'),
  ];
}

class _WalletRepository implements PaymentMethodRepository {
  PaymentMethod method = const PaymentMethod(id: 'id', name: 'Chase', type: 'credit', closingDay: 5, color: '#5A8BFC');
  int listCount = 0;
  String? savedName;

  @override
  Future<List<PaymentMethod>> listPaymentMethods() async { listCount++; return [method]; }
  @override
  Future<PaymentMethod> updatePaymentMethod({required String paymentMethodId, String? name, int? closingDay, bool clearClosingDay = false, String? color}) async {
    savedName = name;
    return method = PaymentMethod(id: paymentMethodId, name: name!, type: 'credit', closingDay: closingDay, color: color!);
  }
  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) => throw UnimplementedError();
  @override
  Future<void> createCashLike({required String name, required String color}) => throw UnimplementedError();
}
