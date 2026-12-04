import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/receipt_review_page.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });

  void setSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'receipt review matches design and checks edited amounts against original total',
    (tester) async {
      setSize(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(402, 874),
              padding: EdgeInsets.only(top: 62, bottom: 34),
            ),
            child: ReceiptReviewPage(date: DateTime(2026, 8, 24)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit receipt'), findsOneWidget);
      expect(find.text('✦ AI sorted'), findsOneWidget);
      expect(find.text('Matches the receipt total'), findsOneWidget);
      expect(find.text('Save \$19.73'), findsOneWidget);

      await tester.tap(find.byKey(const Key('receipt-save')));
      await tester.pumpAndSettle();
      expect(
        find.text('This is a sample receipt. Capture a receipt before saving.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('receipt-review-page')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('receipt-item-amount-0')),
        '1000',
      );
      await tester.pump();
      expect(find.text('Matches the receipt total'), findsNothing);
      expect(
        find.text('Receipt total \$19.73 · Check amounts'),
        findsOneWidget,
      );
      expect(find.text('Save \$20.74'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Scan a receipt opens review and back returns to home', (
    tester,
  ) async {
    setSize(tester);
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-scanReceipt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-review-page')), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-review-page')), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
