import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/calendar/calendar.dart';
import 'package:spending_tracker/home/widgets/home_calendar.dart';
import 'package:spending_tracker/home/widgets/home_search_results.dart';
import 'package:spending_tracker/models/transaction_search.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'support/calendar_fixtures.dart';

void main() {
  testWidgets('선택일은 파란 테두리를 표시하고 마감일 색도 유지한다', (tester) async {
    final json = calendarJson();
    ((json['days'] as List)[11] as Map<String, dynamic>)['closing_cards'] = [((json['cards'] as List).first)];
    final state = CalendarState(selectedDate: DateTime.utc(2026, 10, 11), period: CalendarPeriod.fromJson(json));
    var selected = DateTime(2026, 10, 11);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (context, setState) => HomeCalendar(month: DateTime(2026, 10), selectedDate: selected, view: 1, showSearch: false, search: '', liveState: state, onDateSelected: (date) => setState(() => selected = date))))));
    final first = find.byKey(const Key('home-selected-2026-10-11'));
    final decoration = tester.widget<DecoratedBox>(first).decoration as BoxDecoration;
    expect((decoration.border! as Border).top.color, AppPalette.accentBlue);
    await tester.tap(find.byKey(const Key('home-day-2026-10-12')));
    await tester.pump();
    expect(first, findsNothing);
    expect(find.byKey(const Key('home-selected-2026-10-12')), findsOneWidget);
    final closing = tester.widget<DecoratedBox>(find.byKey(const Key('home-selected-closing-border'))).decoration as BoxDecoration;
    expect((closing.border! as Border).top.color, const Color(0xFF1234AB));
  });

  testWidgets('오늘을 선택해도 선택 테두리는 추가하지 않는다', (tester) async {
    final now = DateTime.now();
    final json = calendarJson(start: '${now.year}-${now.month.toString().padLeft(2, '0')}-01', end: '${DateTime(now.year, now.month + 1, 0).year}-${DateTime(now.year, now.month + 1, 0).month.toString().padLeft(2, '0')}-${DateTime(now.year, now.month + 1, 0).day}');
    final state = CalendarState(selectedDate: now, period: CalendarPeriod.fromJson(json));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeCalendar(month: now, selectedDate: now, view: 1, showSearch: false, search: '', liveState: state, onDateSelected: (_) {}))));
    expect(find.byKey(Key('home-selected-${now.year}-${now.month}-${now.day}')), findsNothing);
  });

  testWidgets('검색 결과는 이름과 가격이 같은 품목도 각각 표시한다', (tester) async {
    final result = TransactionSearchResult.fromJson({
      'matched_dates': ['2026-10-20'],
      'item_count': 2,
      'store_count': 1,
      'matched_items_total_cents': 1000,
      'items': [
        for (final id in ['coffee-first', 'coffee-second'])
          {
            'item_id': id,
            'transaction_id': 'purchase',
            'name': 'Coffee',
            'category_name': 'Dining',
            'transacted_at': '2026-10-20',
            'amount_cents': 500,
            'matched_fields': ['item'],
          },
      ],
    });
    final selected = <String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeSearchResults(
      search: 'Coffee',
      month: DateTime(2026, 10),
      searchCategory: 0,
      onCategoryChanged: (_) {},
      result: result,
      onItemTap: (_, transactionId) => selected.add(transactionId),
    ))));

    expect(tester.takeException(), isNull);
    final names = find.text('Coffee');
    expect(names, findsExactly(2));
    expect(find.byKey(const Key('home-search-item-coffee-first')), findsOneWidget);
    expect(find.byKey(const Key('home-search-item-coffee-second')), findsOneWidget);
    expect(find.text(r'$5.00'), findsExactly(2));
    await tester.tap(names.first);
    await tester.tap(names.last);
    expect(selected, ['purchase', 'purchase']);
  });

  testWidgets('회원 검색은 일치하지 않은 날짜를 흐리게 하고 선택을 막는다', (tester) async {
    final json = calendarJson();
    final day = (json['days'] as List)[11] as Map<String, dynamic>;
    day['closing_cards'] = [((json['cards'] as List).first)];
    final state = CalendarState(selectedDate: DateTime.utc(2026, 10, 20), period: CalendarPeriod.fromJson(json));
    final selected = <DateTime>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeCalendar(month: DateTime(2026, 10), selectedDate: DateTime(2026, 10, 20), view: 1, showSearch: true, search: 'coffee', liveState: state, matchedDates: {DateTime.utc(2026, 10, 20)}, onDateSelected: selected.add))));
    final matched = find.byKey(const Key('home-day-2026-10-20'));
    final closing = find.byKey(const Key('home-day-2026-10-12'));
    Opacity opacity(Finder finder) => tester.widget<Opacity>(find.ancestor(of: finder, matching: find.byType(Opacity)).first);
    expect(opacity(matched).opacity, 1);
    expect(opacity(closing).opacity, .35);
    final closingBox = tester.widget<Container>(closing).foregroundDecoration! as BoxDecoration;
    expect((closingBox.border! as Border).top.color, const Color(0xFF1234AB));
    expect(tester.widget<Container>(matched).foregroundDecoration, isNull);
    await tester.tap(closing);
    expect(selected, isEmpty);
    await tester.tap(matched);
    expect(selected.single.day, 20);
  });
}
