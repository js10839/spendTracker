import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/home/widgets/payment_method_sheet.dart';

import 'support/home_fixtures.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Finder fieldText(String value) => find.descendant(
    of: find.byKey(const Key('receipt-payment')),
    matching: find.text(value),
  );

  testWidgets('가입자의 결제수단 선택은 Done으로 확정하고 취소 시 유지한다', (tester) async {
    setSize(tester, const Size(402, 874));
    await tester.pumpWidget(MaterialApp(
      home: ManualEntryPage(
        date: DateTime(2026, 8, 24),
        methods: HomeFixtureData.paymentMethods,
        onSave: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();
    final fieldRect = tester.getRect(find.byKey(const Key('receipt-payment')));
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    expect(find.byType(PaymentMethodSheet), findsOneWidget);
    for (final name in HomeFixtureData.cardNames.skip(1)) {
      expect(
        find.descendant(
          of: find.byType(PaymentMethodSheet),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byType(PaymentMethodSheet),
        matching: find.text('All'),
      ),
      findsNothing,
    );
    expect(find.text('· 5th'), findsOneWidget);
    expect(find.text('· 15th'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('receipt-payment-highlight'))),
      fieldRect,
    );
    expect(find.byKey(const Key('receipt-payment-dim')), findsOneWidget);
    await tester.tap(find.byKey(const Key('payment-method-2')));
    await tester.pumpAndSettle();
    expect(fieldText('+ Add card'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payment-method-done')));
    await tester.pumpAndSettle();
    expect(fieldText('Amex'), findsOneWidget);
    expect(find.byKey(const Key('receipt-payment-dim')), findsNothing);
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payment-method-3')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 10));
    await tester.pumpAndSettle();
    expect(fieldText('Amex'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('등록 카드가 없으면 안내하고 Done을 비활성화한다', (tester) async {
    setSize(tester, const Size(402, 874));
    await tester.pumpWidget(MaterialApp(
      home: ManualEntryPage(date: DateTime(2026, 8, 24), onSave: (_) async {}),
    ));
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No cards available'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('payment-method-done'))).onPressed, isNull);
    expect(find.byKey(const Key('payment-method-add-new')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('회원 목록에는 게스트 카드가 섞이지 않는다', (tester) async {
    setSize(tester, const Size(402, 874));
    final methods = [
      CalendarPaymentMethod(
        id: 'real',
        name: 'My card',
        color: '#5A8BFC',
        type: 'credit',
        closingDay: 21,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: ManualEntryPage(
          date: DateTime(2026, 8, 24),
          methods: methods,
          onSave: (_) async {},
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    expect(find.text('My card'), findsOneWidget);
    expect(find.text('· 21st'), findsOneWidget);
    expect(find.text('Chase'), findsNothing);
    expect(find.byKey(const Key('payment-method-add-new')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('작은 화면과 큰 글꼴에서 카드와 Done까지 스크롤할 수 있다', (tester) async {
    setSize(tester, const Size(320, 480));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: ManualEntryPage(
          date: DateTime(2026, 8, 24),
          methods: HomeFixtureData.paymentMethods,
          onSave: (_) async {},
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('payment-method-1')));
    await tester.tap(find.byKey(const Key('payment-method-1')));
    await tester.ensureVisible(find.byKey(const Key('payment-method-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payment-method-done')));
    await tester.pumpAndSettle();
    expect(fieldText('Chase'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
