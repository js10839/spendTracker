import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:spending_tracker/home/widgets/home_header.dart';

void main() {
  testWidgets('긴 카드 이름보다 기간과 화살표 공간을 먼저 확보한다', (tester) async {
    final font = FontLoader('Outfit')..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final search = TextEditingController();
    addTearDown(search.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeHeader(
      amount: 0, income: 0, totalMode: HomeTotalMode.spending, onTotalTap: () {}, card: 1, view: 1,
      month: DateTime(2026, 12), showSearch: false, search: search,
      filterLink: LayerLink(), monthLink: LayerLink(), filterAnchorKey: GlobalKey(), monthAnchorKey: GlobalKey(), monthControlWidth: 0,
      onViewChanged: (_) {}, onOpenFilter: () {}, onOpenMonthPicker: () {}, onMoveMonth: (_) {}, onOpenSearch: () {}, onCancelSearch: () {}, onSearchChanged: (_) {},
      liveFilterName: 'Chase Freedom Unlimited Extra Long Card', liveRangeLabel: 'Nov – Dec 2026',
    ))));
    final name = tester.widget<Text>(find.text('Chase Freedom Unlimited Extra Long Card'));
    expect(name.overflow, TextOverflow.ellipsis);
    final month = find.byKey(const Key('home-month-switcher'));
    final text = find.text('Nov – Dec 2026');
    expect(tester.getSize(month).width, greaterThan(tester.getSize(text).width + 56));
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
