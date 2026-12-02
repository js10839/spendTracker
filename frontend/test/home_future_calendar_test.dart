import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/calendar/calendar.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/home/widgets/home_calendar.dart';

import 'support/calendar_fixtures.dart';

void main() {
  testWidgets('미래 날짜는 기본 스타일을 사용하며 급여와 마감일 표시를 보존한다', (tester) async {
    final now = DateTime.now();
    final month = DateTime.utc(now.year, now.month + 1);
    final start = calendarDateKey(month);
    final end = calendarDateKey(DateTime.utc(month.year, month.month + 1).subtract(const Duration(days: 1)));
    final json = calendarJson(start: start, end: end);
    final days = json['days'] as List;
    final payday = days[1] as Map<String, dynamic>;
    final paydayDate = payday['date'] as String;
    payday['income'] = [{'status':'planned','income_type':'paycheck','amount_cents':240000,'display_date':paydayDate}];
    final closing = days[2] as Map<String, dynamic>;
    closing['closing_cards'] = [(json['cards'] as List).first];
    final both = days[3] as Map<String, dynamic>;
    final bothDate = both['date'] as String;
    both['income'] = [{'status':'planned','income_type':'paycheck','amount_cents':240000,'display_date':bothDate}];
    both['closing_cards'] = [(json['cards'] as List).first];
    final state = CalendarState(selectedDate: month, period: CalendarPeriod.fromJson(json));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeCalendar(month: month, selectedDate: month, card: 0, view: 1, showSearch: false, search: '', liveState: state, onDateSelected: (_) {}))));
    Container cell(int day) => tester.widget(find.byKey(Key('home-day-${month.year}-${month.month}-$day')));
    final ordinary = cell(1);
    expect((ordinary.decoration! as BoxDecoration).color, AppTokens.background);
    expect(((ordinary.foregroundDecoration! as BoxDecoration).border! as Border).top.color, AppTokens.borderSubtle);
    expect((cell(2).decoration! as BoxDecoration).color, AppTokens.brandLime.withValues(alpha: .4));
    expect(((cell(3).foregroundDecoration! as BoxDecoration).border! as Border).top.color, const Color(0xFF1234AB));
    expect((cell(4).decoration! as BoxDecoration).color, AppTokens.brandLime.withValues(alpha: .4));
    expect(((cell(4).foregroundDecoration! as BoxDecoration).border! as Border).top.color, const Color(0xFF1234AB));
    expect(find.byKey(Key('home-income-${month.year}-${month.month}-2')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('확정 수입만 Simple과 Detail에 표시하고 지출 및 카드 점과 함께 들어간다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final month = DateTime.utc(now.year, now.month + 1);
    final json = calendarJson(start: calendarDateKey(month), end: calendarDateKey(DateTime.utc(month.year, month.month + 1).subtract(const Duration(days: 1))));
    final day = (json['days'] as List)[1] as Map<String, dynamic>;
    final date = day['date'] as String;
    day['income'] = [
      {'status':'received','income_type':'cashback','amount_cents':1000,'display_date':date},
      {'status':'planned','income_type':'paycheck','amount_cents':240000,'display_date':date},
    ];
    day['received_income_cents'] = 1000;
    day['spending_cents'] = 500;
    day['dots'] = [{'payment_method_id':'chase','label':'Chase','color':'#1234AB','transaction_count':1}];
    final state = CalendarState(selectedDate: month, period: CalendarPeriod.fromJson(json));
    for (final view in [0, 1]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeCalendar(month: month, selectedDate: month, card: 0, view: view, showSearch: false, search: '', liveState: state, onDateSelected: (_) {}))));
      await tester.pumpAndSettle();
      expect(find.text('+\$10.00'), findsOneWidget);
      expect(find.text('+\$2400.00'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
