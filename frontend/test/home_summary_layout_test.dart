import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/home/home_transaction_models.dart';
import 'package:spending_tracker/home/widgets/home_transaction_section.dart';

void main() {
  for (final date in [DateTime(2027, 8, 1), DateTime(2026, 8, 24)]) {
    testWidgets('좁은 화면의 거래 요약이 빈 날과 거래가 있는 날에 맞게 표시된다: $date', (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeTransactionSection(
        selectedDate: date,
        transactions: date.day == 1 ? const [] : const [HomeTransactionData(
          id: 'expense', merchant: 'Store', method: HomeTransactionMethod('card', 'Card', AppPalette.accentBlue), cents: 949, itemCount: 1,
          items: [HomeTransactionItem('groceries', 'Groceries', 'Food', 949)],
        )],
        isToday: date.day == 24, view: 1, expanded: false,
        expandedTransactions: const {},
        onExpand: () {}, onCollapse: () {}, onCollapseAll: () {},
        onToggleTransaction: (_, _) {}, onOpenNoteEditor: (_) {},
      ))));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const Key('home-day-summary')));
      expect(box.width, lessThanOrEqualTo(320));
      expect(find.byKey(const Key('home-day-edit-icon')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
