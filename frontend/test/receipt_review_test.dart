import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/data/receipts/receipt_repository.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/receipt_review_page.dart';
import 'package:spending_tracker/home/receipt_scan_page.dart';
import 'package:spending_tracker/models/manual_transaction.dart';

import 'support/home_fixtures.dart';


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
      final date = DateTime(2026, 8, 24);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(402, 874),
              padding: EdgeInsets.only(top: 62, bottom: 34),
            ),
            child: ReceiptReviewPage(
              date: date,
              initialValue: ManualTransaction(
                date: date,
                paymentMethodId: HomeFixtureData.paymentMethods.first.id,
                merchant: 'Trader Joe’s',
                items: const [
                  ManualTransactionItem(name: 'Chicken thighs', categoryId: 'grocery', amountCents: 899),
                  ManualTransactionItem(name: 'Dish soap', categoryId: 'living', amountCents: 329),
                  ManualTransactionItem(name: 'Flower bouquet', categoryId: 'etc', amountCents: 599),
                ],
                taxCents: 146,
                tipCents: 0,
                memo: '',
              ),
              receiptTotalCents: 1973,
              methods: HomeFixtureData.paymentMethods,
              categories: const {'grocery': 'Food', 'living': 'Living', 'etc': 'Etc'},
              onSave: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit receipt'), findsOneWidget);
      expect(find.text('✦ AI sorted'), findsOneWidget);
      expect(find.text('Matches the receipt total'), findsOneWidget);
      expect(find.text('Save \$19.73'), findsOneWidget);
      expect(find.byKey(const Key('receipt-verification')), findsNothing);

      final savePosition = tester.getTopLeft(find.byKey(const Key('receipt-save')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Matches the receipt total'), findsNothing);
      expect(tester.getTopLeft(find.byKey(const Key('receipt-save'))), savePosition);

      // 금액과 무관한 수정으로 이미 사라진 토스트를 다시 띄우지 않는다.
      await tester.enterText(find.byKey(const Key('receipt-merchant')), 'Market');
      await tester.pumpAndSettle();
      expect(find.text('Matches the receipt total'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('receipt-item-amount-0')),
        '1000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Matches the receipt total'), findsNothing);
      expect(
        find.text('Receipt total \$19.73 · Check amounts'),
        findsOneWidget,
      );
      expect(find.text('Save \$20.74'), findsOneWidget);

      // 다시 일치하면 재표시하고, 표시 도중 달라지면 바로 숨긴다.
      await tester.enterText(find.byKey(const Key('receipt-item-amount-0')), '899');
      await tester.pumpAndSettle();
      expect(find.text('Matches the receipt total'), findsOneWidget);
      expect(find.byKey(const Key('receipt-verification')), findsNothing);
      await tester.enterText(find.byKey(const Key('receipt-item-amount-0')), '1000');
      await tester.pumpAndSettle();
      expect(find.text('Matches the receipt total'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('게스트 영수증 스캔은 사진 선택 전에 가입을 안내한다', (
    tester,
  ) async {
    setSize(tester);
    final previous = ReceiptRepository.instance;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => null,
    );
    ReceiptRepository.instance = ReceiptRepository(api);
    addTearDown(() {
      ReceiptRepository.instance = previous;
      api.close();
    });
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-scanReceipt')));
    await tester.pumpAndSettle();
    expect(find.text('Create an account to save'), findsOneWidget);
    expect(find.byType(ReceiptScanPage), findsNothing);
    expect(find.byKey(const Key('receipt-review-page')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
