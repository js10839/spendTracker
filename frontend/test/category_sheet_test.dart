import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/home/widgets/category_sheet.dart';
import 'package:spending_tracker/design_system/page_indicator.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ManualEntryPage(
          date: DateTime(2026, 8, 24),
          onSave: (_) async => fail('Category selection must not save'),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('receipt-item-name-0')),
      'Dish soap',
    );
    await tester.tap(find.byKey(const Key('receipt-item-category-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final movingTop = tester
        .getTopLeft(find.byKey(const Key('category-sheet')))
        .dy;
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('category-sheet'))).dy,
      lessThan(movingTop),
    );
  }

  testWidgets(
    'slides up, previews both pages, selects per item and cancels without saving',
    (tester) async {
      await open(tester);
      expect(find.text('Category for “Dish soap”'), findsOneWidget);
      expect(find.text('What was bought, not where'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('category-living'))),
        const Size(110, 82),
      );
      expect(
        find.byKey(const Key('category-education')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('category-living')));
      await tester.pumpAndSettle();
      expect(find.byType(CategorySheet), findsNothing);
      expect(find.text('Living'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('receipt-save')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('receipt-item-category-0')));
      await tester.pumpAndSettle();
      final selected = tester.widget<Semantics>(
        find
            .ancestor(
              of: find.byKey(const Key('category-living')),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(selected.properties.selected, isTrue);
      await tester.drag(
        find.byKey(const Key('category-pager')),
        const Offset(-350, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppPageIndicator>(find.byType(AppPageIndicator))
            .activeIndex,
        1,
      );
      expect(
        find.byKey(const Key('category-etc')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('category-coffee')));
      await tester.pumpAndSettle();
      expect(find.text('Coffee'), findsOneWidget);
      await tester.tap(find.byKey(const Key('receipt-item-category-0')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppPageIndicator>(find.byType(AppPageIndicator))
            .activeIndex,
        0,
      );
      await tester.tapAt(const Offset(5, 20));
      await tester.pumpAndSettle();
      expect(find.text('Coffee'), findsOneWidget);
      expect(find.byKey(const Key('receipt-category-dim')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('small screen keeps category tiles scrollable', (tester) async {
    await open(tester, size: const Size(320, 568));
    await tester.drag(
      find.byKey(const Key('category-pager')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('category-education')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('category-education')));
    await tester.pumpAndSettle();
    expect(find.text('Education'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
