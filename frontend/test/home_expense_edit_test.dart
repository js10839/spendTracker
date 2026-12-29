import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/navigation/expense_changes.dart';

import 'support/calendar_fixtures.dart';

void main() {
  setUp(
    () =>
        SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true}),
  );

  testWidgets('375px 회원 거래 수정은 실패 후 입력을 유지하고 재시도 시 품목 ID를 보존한다', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final previous = CalendarAccess.instance;
    final source = FakeCalendarDataSource();
    final updates = <Map<String, dynamic>>[];
    final paths = <String>[];
    var merchant = 'Cafe';
    var searches = 0;
    source.loader = (request) async {
      final calendar = calendarJson();
      final day = detailedDayJson();
      (day['transactions'] as List).first['merchant'] = merchant;
      ((day['transactions'] as List).first['items'] as List).add({
        'id': 'old-item',
        'name': 'Cookie',
        'category_id': 'grocery',
        'amount_cents': 100,
      });
      (calendar['days'] as List)[19] = day;
      return CalendarPeriod.fromJson(calendar);
    };
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.test'),
      accessToken: () => 'token',
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'PUT') {
          paths.add(path);
          updates.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (updates.length == 1) return http.Response('{}', 500);
          merchant = updates.last['merchant'] as String;
          return http.Response('{"id":"purchase"}', 200);
        }
        if (path == '/categories') {
          return http.Response(
            '[{"id":"dining","name":"Dining"},{"id":"grocery","name":"Grocery"}]',
            200,
          );
        }
        if (path.endsWith('/income-plans')) return http.Response('[]', 200);
        if (path.endsWith('/transactions/search')) {
          searches++;
          return http.Response(
            jsonEncode({
              'matched_dates': ['2026-10-20'],
              'item_count': 1,
              'store_count': 1,
              'matched_items_total_cents': 500,
              'items': [
                {
                  'item_id': 'coffee',
                  'transaction_id': 'purchase',
                  'name': 'Coffee',
                  'merchant': merchant,
                  'category_id': 'dining',
                  'category_name': 'Dining',
                  'transacted_at': '2026-10-20',
                  'amount_cents': 500,
                  'matched_fields': ['item'],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('[{"id":"personal","name":"Personal"}]', 200);
      }),
    );
    CalendarAccess.instance = CalendarAccess(
      ledgers: LedgerRepository(api),
      dataSource: source,
    );
    addTearDown(() {
      CalendarAccess.instance = previous;
      api.close();
    });
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-search-button')));
    await tester.pumpAndSettle();
    final search = find.descendant(
      of: find.byKey(const Key('home-search-field')),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'Coffee');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(searches, 1);
    final result = find.byKey(const Key('home-search-item-coffee'));
    final homeScroll = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(result, 200, scrollable: homeScroll);
    await tester.pumpAndSettle();
    await tester.tap(result);
    await tester.pumpAndSettle();
    await _openEdit(tester, 'Cafe');
    expect(find.text('Edit expense'), findsOneWidget);
    expect(find.text('Delete expense', skipOffstage: false), findsNothing);
    expect(find.text('Oct 20'), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-date')));
    await tester.pumpAndSettle();
    expect(find.text('When did you pay?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Oct 20'), findsOneWidget);
    expect(find.text('Chase'), findsOneWidget);
    final merchantField = find.byKey(const Key('receipt-merchant'));
    final firstItem = find.byKey(const Key('receipt-item-name-0'));
    expect(tester.widget<TextField>(merchantField).controller!.text, 'Cafe');
    expect(tester.widget<TextField>(firstItem).controller!.text, 'Coffee');

    final save = find.byKey(const Key('receipt-save'));
    final saveElement = tester.element(save);
    final saveRect = tester.getRect(save);
    const keyboardInset = FakeViewPadding(bottom: 290);
    tester.view.viewInsets = keyboardInset;
    await tester.enterText(merchantField, 'Cafe Updated');
    await tester.pumpAndSettle();
    expect(tester.element(save), same(saveElement));
    expect(tester.getRect(save), saveRect.translate(0, -keyboardInset.bottom));
    expect(save.hitTestable(), findsOneWidget);
    expect(updates, isEmpty);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Remove item').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receipt-add-item')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('receipt-item-name-1')),
      'Cake',
    );
    await tester.enterText(
      find.byKey(const Key('receipt-item-amount-1')),
      '250',
    );
    await tester.tap(find.byKey(const Key('receipt-item-category-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('category-grocery')));
    await tester.pumpAndSettle();

    final revision = expenseRevision.value;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Unable to save. Please try again.'), findsOneWidget);
    final formScroll = find
        .descendant(
          of: find.byKey(const Key('receipt-entry-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(formScroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(merchantField).controller!.text,
      'Cafe Updated',
    );
    expect(expenseRevision.value, revision);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Edit expense'), findsNothing);
    expect(expenseRevision.value, revision + 1);
    expect(paths, List.filled(2, '/ledgers/personal/transactions/purchase'));
    expect(updates.last, {
      'transacted_at': '2026-10-20',
      'payment_method_id': 'chase',
      'merchant': 'Cafe Updated',
      'memo': 'Receipt note',
      'tax_cents': 50,
      'tip_cents': 100,
      'items': [
        {
          'id': 'coffee',
          'name': 'Coffee',
          'category_id': 'dining',
          'amount_cents': 500,
        },
        {'name': 'Cake', 'category_id': 'grocery', 'amount_cents': 250},
      ],
    });
    expect(updates.first, updates.last);
    expect(searches, 2);
    expect(tester.widget<TextField>(search).controller!.text, 'Coffee');
    expect(find.text('Cafe Updated · Oct 20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('게스트 빈 거래 카드에서는 수정 및 삭제 동작이 나타나지 않는다', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    final day = find.byKey(const Key('home-day-detail-toggle'));
    await tester.ensureVisible(day);
    await tester.tap(day);
    await tester.pumpAndSettle();
    await tester.drag(day, const Offset(-115, 0));
    await tester.pumpAndSettle();
    expect(find.text('0 payment methods · 0 items'), findsOneWidget);
    expect(find.text('Edit expense'), findsNothing);
    expect(find.text('Delete expense'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// 실제 홈 거래를 스와이프하여 편집 화면을 연다.
Future<void> _openEdit(WidgetTester tester, String merchant) async {
  final row = find.byKey(Key('home-merchant-0-$merchant'));
  await tester.ensureVisible(row);
  await tester.drag(row, const Offset(-115, 0));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('home-swipe-Edit expense')));
  await tester.pumpAndSettle();
}
