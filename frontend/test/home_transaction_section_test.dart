import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/design_system/app_icon.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/design_system/swipe_actions.dart';
import 'package:spending_tracker/home/home_transaction_data.dart';
import 'package:spending_tracker/home/home_transaction_models.dart';
import 'package:spending_tracker/home/widgets/home_transaction_section.dart';

import 'support/calendar_fixtures.dart';

/// 날짜와 거래의 펼침 상태를 실제 화면처럼 유지한다.
Widget _fixture(List<HomeTransactionData> transactions, {double sidePadding = 0}) {
  var dayExpanded = true;
  final expanded = <int>{};
  return MaterialApp(home: Scaffold(body: Padding(padding: EdgeInsets.symmetric(horizontal: sidePadding), child: StatefulBuilder(builder: (context, setState) => HomeTransactionSection(
    selectedDate: DateTime(2026, 8, 24), transactions: transactions, isToday: true, view: 1,
    expanded: dayExpanded, expandedTransactions: expanded,
    onExpand: () => setState(() => dayExpanded = true), onCollapse: () => setState(() => dayExpanded = false),
    onCollapseAll: () => setState(expanded.clear),
    onToggleTransaction: (index, _) => setState(() { if (!expanded.remove(index)) expanded.add(index); }),
    onOpenNoteEditor: (_) {},
  )))));
}

void main() {
  const chase = HomeTransactionMethod('chase', 'Chase', AppPalette.accentBlue);
  const amex = HomeTransactionMethod('amex', 'Amex', AppPalette.accentSky);
  HomeTransactionData transaction(String id, HomeTransactionMethod method, int cents, {List<HomeTransactionItem> items = const [], String? memo}) => HomeTransactionData(id: id, merchant: id, method: method, cents: cents, itemCount: items.length, items: items, memo: memo);

  testWidgets('안내는 버튼 없이 행을 좌우로 흔들고 동작 줄이기 설정에서는 생략한다', (tester) async {
    var completed = 0;
    Widget fixture(bool reduced) => MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: reduced), child: Scaffold(body: AppSwipeActionsGroup(child: AppSwipeActions(itemId: 'a', showHint: true, onHintFinished: () => completed++, actions: const [SizedBox(key: Key('hint-action'), width: 40, height: 40)], child: const SizedBox(height: 60, child: Text('Row')))))));
    await tester.pumpWidget(fixture(false));
    await tester.pump();
    final initialHeight = tester.getSize(find.byType(AppSwipeActions)).height;
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(find.byType(AppSwipeActions)).height, initialHeight);
    expect(find.byType(Transform), findsWidgets);
    final transform = tester.widget<Transform>(find.descendant(of: find.byType(AppSwipeActions), matching: find.byType(Transform)).first);
    expect(transform.transform.getTranslation().x, lessThan(0));
    expect(find.byKey(const Key('hint-action')), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    final rightTransform = tester.widget<Transform>(find.descendant(of: find.byType(AppSwipeActions), matching: find.byType(Transform)).first);
    expect(rightTransform.transform.getTranslation().x, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.getSize(find.byType(AppSwipeActions)).height, initialHeight);
    final fadedTransform = tester.widget<Transform>(find.descendant(of: find.byType(AppSwipeActions), matching: find.byType(Transform)).first);
    expect(fadedTransform.transform.getTranslation().x, 0);
    final fadedBox = tester.widget<Container>(find.descendant(of: find.byType(AppSwipeActions), matching: find.byType(Container)).first);
    final fadedColor = (fadedBox.decoration! as BoxDecoration).color;
    expect(fadedColor, isNot(AppTokens.surface));
    expect(fadedColor, isNot(AppTokens.background));
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.getSize(find.byType(AppSwipeActions)).height, initialHeight);
    expect(completed, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(fixture(true));
    await tester.pump();
    expect(completed, 2);
    final reducedTransform = tester.widget<Transform>(find.descendant(of: find.byType(AppSwipeActions), matching: find.byType(Transform)).first);
    expect(reducedTransform.transform.getTranslation().x, 0);
  });

  testWidgets('거래를 스와이프하면 해당 행의 수정·삭제 버튼만 열리고 다른 행을 열면 닫힌다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('A', chase, 100), transaction('B', amex, 200)]));
    final first = find.byKey(const Key('home-merchant-0-A'));
    final second = find.byKey(const Key('home-merchant-1-B'));
    final firstSwipe = find.ancestor(of: first, matching: find.byType(AppSwipeActions));
    final initialHeight = tester.getSize(find.byKey(const Key('home-day-summary'))).height;
    expect(find.byKey(const Key('home-swipe-Edit expense')), findsNothing);
    await tester.drag(first, const Offset(-115, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('home-day-summary'))).height, initialHeight);
    final background = tester.getRect(find.descendant(of: firstSwipe, matching: find.byKey(const Key('swipe-row-background'))));
    final above = tester.getRect(find.byKey(const Key('home-day-divider-0-A')));
    final below = tester.getRect(find.byKey(const Key('home-day-divider-1-B')));
    expect(background.top - above.bottom, 10);
    expect(below.top - background.bottom, 10);
    expect(find.byKey(const Key('home-swipe-Edit expense')), findsOneWidget);
    final deleteAction = find.byKey(const Key('home-swipe-Delete expense'));
    final trash = find.descendant(of: deleteAction, matching: find.byType(AppTrashIcon));
    expect(tester.getSize(deleteAction), const Size.square(40));
    expect(tester.widget<AppTrashIcon>(trash).color, AppTokens.textInverse);
    await tester.tap(find.byKey(const Key('home-swipe-Edit expense')));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-swipe-Delete expense')));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    await tester.drag(second, const Offset(-115, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-swipe-Edit expense')), findsOneWidget);
    final secondSwipe = find.ancestor(of: second, matching: find.byType(AppSwipeActions));
    expect(find.descendant(of: firstSwipe, matching: find.byKey(const Key('home-swipe-Edit expense'))), findsNothing);
    expect(find.descendant(of: secondSwipe, matching: find.byKey(const Key('home-swipe-Edit expense'))), findsOneWidget);
    await tester.drag(second, const Offset(115, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-swipe-Edit expense')), findsNothing);
    await tester.drag(second, const Offset(-115, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-day-detail-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-swipe-Edit expense')), findsNothing);
  });

  testWidgets('거래 행은 드래그를 놓은 뒤 열림 위치까지 이동한다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('A', chase, 100)]));
    final row = find.byKey(const Key('home-merchant-0-A'));
    final start = tester.getTopLeft(row).dx;
    final gesture = await tester.startGesture(tester.getCenter(row));
    await gesture.moveBy(const Offset(-20, 0));
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump();
    final dragged = tester.getTopLeft(row).dx;
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    final halfway = tester.getTopLeft(row).dx;
    await tester.pumpAndSettle();
    final settled = tester.getTopLeft(row).dx;
    expect(dragged, lessThan(start));
    expect(halfway, lessThan(dragged));
    expect(halfway, greaterThan(settled));
  });

  testWidgets('거래 행에서 세로로 밀면 목록이 스크롤된다', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppSwipeActionsGroup(child: ListView(controller: controller, children: [
      for (var i = 0; i < 30; i++) AppSwipeActions(itemId: i, actions: const [SizedBox(width: 40, height: 40)], child: SizedBox(height: 60, child: Text('Row $i'))),
    ])))));
    await tester.drag(find.text('Row 1'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  });

  testWidgets('거래 없는 날짜는 0을 표시하고 화살표만 바뀐다', (tester) async {
    await tester.pumpWidget(_fixture([]));
    expect(find.text('\$0'), findsOneWidget);
    expect(find.text('0 payment methods · 0 items'), findsOneWidget);
    expect(find.byKey(const Key('home-day-method-bar')), findsNothing);
    final card = find.byKey(const Key('home-day-summary'));
    final height = tester.getSize(card).height;
    await tester.tap(find.byKey(const Key('home-day-detail-toggle')));
    await tester.pump();
    expect(tester.getSize(card).height, height);
    expect(tester.widget<RotatedBox>(find.ancestor(of: find.byKey(const Key('home-day-detail-chevron')), matching: find.byType(RotatedBox))).quarterTurns, 2);
    expect(find.byKey(const Key('home-day-collapse-all')), findsNothing);
  });

  testWidgets('일별 거래 카드는 300ms 동안 접히고 다시 펼쳐진다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('A', chase, 100), transaction('B', amex, 200)]));
    final card = find.byType(HomeTransactionSection);
    final expandedHeight = tester.getSize(card).height;
    await tester.tap(find.byKey(const Key('home-day-detail-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final halfway = tester.getSize(card).height;
    await tester.pumpAndSettle();
    final collapsedHeight = tester.getSize(card).height;
    expect(halfway, lessThan(expandedHeight));
    expect(halfway, greaterThan(collapsedHeight));
    await tester.tap(find.byKey(const Key('home-day-summary')));
    await tester.pumpAndSettle();
    expect(tester.getSize(card).height, closeTo(expandedHeight, .1));
  });

  testWidgets('품목 없는 거래는 펼쳤을 때 메모가 표시된다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('Empty', chase, 100, memo: 'Saved note')]));
    final row = find.byKey(const Key('home-merchant-0-Empty'));
    final group = find.byKey(const Key('home-merchant-group-0'));
    final arrow = find.byKey(const Key('home-merchant-chevron-0'));
    expect(tester.widget<AppIcon>(arrow).icon, AppIconData.chevronDown);
    expect(find.text('Saved note'), findsNothing);
    await tester.tap(row);
    await tester.pump();
    expect(tester.widget<AppIcon>(arrow).icon, AppIconData.chevronUp);
    expect(group, findsOneWidget);
    expect(find.text('Saved note'), findsOneWidget);
    expect(find.text('+ Add note'), findsNothing);
    expect(find.byKey(const Key('home-day-collapse-all')), findsNothing);
  });

  testWidgets('메모는 거래를 펼쳤을 때만 표시된다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('Store', chase, 100, items: const [HomeTransactionItem('test-item', 'Item', null, 100)], memo: 'Saved note')]));
    final row = find.byKey(const Key('home-merchant-0-Store'));
    final note = find.byKey(const Key('home-merchant-note-0-Store'));
    expect(note, findsNothing);
    await tester.tap(row);
    await tester.pump();
    expect(note, findsOneWidget);
    expect(find.descendant(of: note, matching: find.text('Saved note')), findsOneWidget);
    expect(find.text('Saved note'), findsOneWidget);
  });

  testWidgets('펼친 거래를 스와이프하면 품목과 메모도 함께 이동한다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('Store', chase, 100, items: const [HomeTransactionItem('test-item', 'Item', null, 100)], memo: 'Saved note')]));
    final row = find.byKey(const Key('home-merchant-0-Store'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(tester.getRect(row).right - tester.getRect(find.descendant(of: row, matching: find.text('\$1.00'))).right, closeTo(36, .1));
    final item = find.text('Item');
    final note = find.text('Saved note');
    final rowX = tester.getTopLeft(row).dx;
    final itemX = tester.getTopLeft(item).dx;
    final noteX = tester.getTopLeft(note).dx;
    final amount = find.byKey(const Key('home-item-amount-test-item'));
    final amountRight = tester.getTopRight(amount).dx;
    final swipeRow = find.byType(AppSwipeActions);
    final rowHeight = tester.getSize(swipeRow).height;
    await tester.drag(item, const Offset(-115, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row).dx - rowX, closeTo(-110, .1));
    expect(tester.getTopLeft(item).dx - itemX, closeTo(-110, .1));
    expect(tester.getTopLeft(note).dx - noteX, closeTo(-110, .1));
    expect(tester.getTopRight(amount).dx - amountRight, closeTo(-106, .1));
    final background = find.byKey(const Key('swipe-row-background'));
    final divider = find.byKey(const Key('home-day-divider-0-Store'));
    expect(tester.getTopLeft(background).dy - tester.getBottomLeft(divider).dy, 10);
    expect(tester.getBottomLeft(background).dy, tester.getBottomLeft(swipeRow).dy);
    expect(tester.getSize(swipeRow).height, rowHeight);
    expect(tester.getTopLeft(find.byKey(const Key('home-swipe-Delete expense'))).dy, closeTo(tester.getTopLeft(row).dy, 3));
    await tester.drag(row, const Offset(115, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopRight(amount).dx, closeTo(amountRight, .1));
  });

  testWidgets('이름과 가격이 같은 거래 품목을 두 줄로 펼친다', (tester) async {
    final day = detailedDayJson();
    final purchase = (day['transactions'] as List<Map<String, dynamic>>).single;
    final items = purchase['items'] as List<Map<String, dynamic>>;
    purchase['items'] = [items.single, {...items.single, 'id': 'coffee-second'}];
    purchase['total_cents'] = 1150;

    final transactions = memberHomeTransactions(CalendarDay.fromJson(day), [], {'dining': 'Dining'});
    await tester.pumpWidget(_fixture(transactions));
    final merchant = find.byKey(const Key('home-merchant-0-Cafe'));
    await tester.tap(merchant);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Coffee'), findsExactly(2));
    expect(find.byKey(const Key('home-item-coffee')), findsOneWidget);
    expect(find.byKey(const Key('home-item-coffee-second')), findsOneWidget);
    expect(find.text(r'$5.00'), findsExactly(2));
    expect(find.descendant(of: merchant, matching: find.text(r'$11.50')), findsOneWidget);
  });

  testWidgets('펼친 카드에는 결제수단 비율 바가 없다', (tester) async {
    await tester.pumpWidget(_fixture([transaction('A', chase, 100), transaction('B', amex, 100)]));
    expect(find.byKey(const Key('home-day-method-bar')), findsNothing);
  });

  testWidgets('375px에서 16px 카테고리 아이콘과 품목·가격을 한 줄에 표시한다', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final font = FontLoader('Outfit')..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
    const shortName = 'Paper towels';
    const longName = 'Kirkland Signature Organic Chicken Breast Family Pack';
    await tester.pumpWidget(_fixture([
      transaction('Costco', chase, 4649, items: const [
        HomeTransactionItem('short', shortName, 'Living', 2199),
        HomeTransactionItem('long', longName, 'Food', 2450),
      ]),
    ], sidePadding: AppSpacing.xl));
    await tester.tap(find.byKey(const Key('home-merchant-0-Costco')));
    await tester.pumpAndSettle();

    final shortTitle = find.text(shortName);
    final longTitle = find.text(longName);
    expect(tester.renderObject<RenderParagraph>(shortTitle).didExceedMaxLines, isFalse);
    expect(tester.renderObject<RenderParagraph>(longTitle).didExceedMaxLines, isTrue);
    final longRow = find.byKey(const Key('home-item-long'));
    final icon = find.descendant(of: longRow, matching: find.byType(AppIcon));
    final badge = find.ancestor(of: find.text('Food'), matching: find.byType(Container)).first;
    final longPrice = find.byKey(const Key('home-item-amount-long'));
    final shortPrice = find.byKey(const Key('home-item-amount-short'));
    expect(tester.getSize(icon), const Size.square(16));
    expect(tester.widget<AppIcon>(icon).icon, AppIconData.shoppingCart1);
    expect(tester.getRect(badge).left - tester.getRect(longTitle).right, closeTo(6, .01));
    expect(tester.getRect(longPrice).left - tester.getRect(badge).right, greaterThanOrEqualTo(AppSpacing.md - .01));
    expect(tester.getCenter(icon).dy, closeTo(tester.getCenter(longPrice).dy, .01));
    expect(tester.getRect(longPrice).right, tester.getRect(shortPrice).right);
    expect(tester.takeException(), isNull);
  });
}
