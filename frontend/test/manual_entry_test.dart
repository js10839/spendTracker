import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/models/manual_transaction.dart';
import 'package:spending_tracker/data/transactions/transaction_repository.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/home/widgets/receipt_editor.dart';

import 'support/home_fixtures.dart';


void main() {
  final method = CalendarPaymentMethod(
    id: 'card-1',
    name: 'Chase',
    type: 'credit',
    color: '#905AFC',
    closingDay: 5,
  );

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

  Future<void> openEntry(
    WidgetTester tester,
    Future<void> Function(ManualTransaction) save,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ManualEntryPage(
                    date: DateTime(2026, 8, 24),
                    methods: [method],
                    categories: const {
                      'food': 'Food',
                      'dining': 'Dining',
                      'refund': 'Refund',
                    },
                    onSave: save,
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> completeItem(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('receipt-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chase'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payment-method-done')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('receipt-item-name-0')),
      'Coffee',
    );
    await tester.enterText(
      find.byKey(const Key('receipt-item-amount-0')),
      '1234',
    );
    await tester.tap(find.byKey(const Key('receipt-item-category-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dining'));
    await tester.pumpAndSettle();
  }

  testWidgets('수정 폼은 기존 값을 표시하고 품목 ID를 보존하며 저장·취소를 위임한다', (tester) async {
    setSize(tester, const Size(402, 874));
    final initial = ManualTransaction(
      date: DateTime(2026, 8, 24),
      paymentMethodId: 'card-1',
      merchant: 'Cafe',
      memo: 'Original note',
      taxCents: 10,
      tipCents: 101,
      items: const [
        ManualTransactionItem(
          id: 'item-1',
          name: 'Coffee',
          categoryId: 'dining',
          amountCents: 1234,
        ),
        ManualTransactionItem(
          id: 'item-2',
          name: 'Cookie',
          categoryId: 'food',
          amountCents: 100,
        ),
      ],
    );
    ManualTransaction? saved, completed;
    var cancelled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReceiptEditor(
            title: 'Edit receipt',
            saveLabel: 'Save changes',
            date: DateTime(2026, 11, 27),
            initialValue: initial,
            methods: [method],
            categories: const {'food': 'Food', 'dining': 'Dining'},
            onSave: (value) async {
              saved = value;
            },
            onSaved: (value) {
              completed = value;
            },
            onCancel: () {
              cancelled = true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit receipt'), findsOneWidget);
    expect(find.text('Save changes'), findsOneWidget);
    expect(find.text('Aug 24'), findsOneWidget);
    expect(find.text('Chase'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('receipt-merchant')))
          .controller!
          .text,
      'Cafe',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('receipt-item-amount-0')))
          .controller!
          .text,
      '12.34',
    );
    await tester.enterText(
      find.byKey(const Key('receipt-item-name-0')),
      'Latte',
    );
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
    await tester.tap(find.byKey(const Key('receipt-save')));
    await tester.pumpAndSettle();
    expect(completed, same(saved));
    expect(saved!.date, initial.date);
    expect(saved!.memo, 'Original note');
    expect(saved!.totalCents, 1595);
    expect(saved!.items.first.id, 'item-1');
    expect(saved!.items.first.name, 'Latte');
    expect(saved!.items.last.id, isNull);
    expect(saved!.items.last.toJson().containsKey('id'), isFalse);
    expect(saved!.items.first.toJson()['id'], 'item-1');
    expect(initial.items.first.name, 'Coffee');
    expect(initial.items.length, 2);
    expect(find.byType(ReceiptEditor), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-back')));
    expect(cancelled, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '마우스 휠로 폼을 스크롤하고 저장 버튼은 고정한다',
    (tester) async {
      setSize(tester, const Size(402, 568));
      await openEntry(tester, (_) async {});
      final list = find.byKey(const Key('receipt-entry-scroll'));
      final controller = tester.widget<ListView>(list).controller!;
      final saveRect = tester.getRect(find.byKey(const Key('receipt-save')));
      expect(controller.position.maxScrollExtent, greaterThan(0));

      final position = tester.getCenter(
        find.byKey(const Key('receipt-item-name-0')),
      );
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: position,
          scrollDelta: const Offset(0, 160),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
      expect(tester.getRect(find.byKey(const Key('receipt-save'))), saveRect);

      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: tester.getCenter(list),
          scrollDelta: const Offset(0, -160),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  testWidgets('음수는 Refund로 분류하고 센트 단위의 음수로 저장한다', (tester) async {
    setSize(tester, const Size(402, 874));
    ManualTransaction? saved;
    await openEntry(tester, (value) async {
      saved = value;
    });
    await completeItem(tester);
    final amount = find.byKey(const Key('receipt-item-amount-0'));
    expect(
      tester.widget<TextField>(amount).keyboardType,
      TextInputType.number,
    );
    await tester.enterText(amount, '-99');
    await tester.pump();
    expect(tester.widget<TextField>(amount).controller!.text, '-0.99');
    final editable = tester
        .state<EditableTextState>(
          find.descendant(of: amount, matching: find.byType(EditableText)),
        )
        .renderEditable;
    expect(editable.text!.toPlainText(), '\$0.99');
    final minus = find.descendant(of: amount, matching: find.text('-'));
    expect(minus, findsOneWidget);
    expect(
      tester.getRect(minus).right,
      lessThanOrEqualTo(editable.localToGlobal(Offset.zero).dx + 1),
    );
    expect(find.text('Refund'), findsOneWidget);
    expect(find.text('-\$0.99'), findsOneWidget);
    await tester.enterText(amount, '-');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('receipt-save')))
          .onPressed,
      isNull,
    );
    await tester.enterText(amount, '-1234');
    await tester.pump();
    await tester.tap(find.byKey(const Key('receipt-save')));
    await tester.pumpAndSettle();
    expect(saved!.items.single.amountCents, -1234);
    expect(saved!.items.single.categoryId, 'refund');
  });

  testWidgets('Refund 선택은 가격을 음수로 바꾸고 키보드의 마이너스 버튼으로 부호를 전환한다', (tester) async {
    setSize(tester, const Size(402, 874));
    await openEntry(tester, (_) async {});
    await completeItem(tester);
    await tester.tap(find.byKey(const Key('receipt-item-category-0')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('category-pager')),
      const Offset(-350, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('category-refund')));
    await tester.pumpAndSettle();
    final amount = find.byKey(const Key('receipt-item-amount-0'));
    expect(tester.widget<TextField>(amount).controller!.text, '-12.34');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(amount);
    await tester.tap(amount);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receipt-amount-minus')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount).controller!.text, '12.34');
    expect(find.text('Refund'), findsNothing);
    await tester.tap(find.byKey(const Key('receipt-amount-minus')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount).controller!.text, '-12.34');
    expect(find.text('Refund'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('금액 숫자 입력과 삭제 시 소수 두 자리를 자동 유지한다', (tester) async {
    setSize(tester, const Size(402, 874));
    await openEntry(tester, (_) async {});
    for (final key in ['receipt-item-amount-0', 'receipt-tax', 'receipt-tip']) {
      final field = find.byKey(ValueKey(key));
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pump();
      final controller = tester.widget<TextField>(field).controller!;
      for (final entry in [('1', '0.01'), ('2', '0.12'), ('3', '1.23')]) {
        final next = '${controller.text}${entry.$1}';
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: next.length),
          ),
        );
        await tester.pump();
        expect(controller.text, entry.$2);
      }
      final deleted = controller.text.substring(0, controller.text.length - 1);
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: deleted,
          selection: TextSelection.collapsed(offset: deleted.length),
        ),
      );
      await tester.pump();
      expect(controller.text, '0.12');
      await tester.enterText(field, '');
      expect(controller.text, isEmpty);
      await tester.enterText(field, '1234567890');
      expect(controller.text, '12345678.90');
      await tester.enterText(field, '12345678901');
      expect(controller.text, '12345678.90');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('가격 입력 시 달러 기호가 숫자 바로 앞에 붙는다', (tester) async {
    setSize(tester, const Size(402, 874));
    await openEntry(tester, (_) async {});
    final amount = find.byKey(const Key('receipt-item-amount-0'));
    for (final value in ['1', '1234', '123456']) {
      await tester.enterText(amount, value);
      await tester.pump();
      final prefix = find.descendant(of: amount, matching: find.text('\$'));
      final editable = tester
          .state<EditableTextState>(
            find.descendant(of: amount, matching: find.byType(EditableText)),
          )
          .renderEditable;
      final numberStart = editable
          .localToGlobal(
            editable
                .getLocalRectForCaret(const TextPosition(offset: 0))
                .topLeft,
          )
          .dx;
      expect(
        numberStart - tester.getRect(prefix).right,
        inInclusiveRange(-1, 3),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Enter manually 메뉴에서 입력 화면을 열고 뒤로 돌아온다', (tester) async {
    setSize(tester, const Size(402, 874));
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    installHomeFixture();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-enterManually')));
    await tester.pumpAndSettle();
    expect(find.byType(ManualEntryPage), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('receipt-save')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('receipt-back')));
    await tester.pumpAndSettle();
    expect(find.byType(ManualEntryPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('품목과 세금·팁 합계를 센트로 저장하며 실패 후 재시도한다', (tester) async {
    setSize(tester, const Size(402, 874));
    var calls = 0;
    ManualTransaction? saved;
    await openEntry(tester, (value) async {
      calls++;
      if (calls == 1) throw StateError('offline');
      saved = value;
    });
    await tester.enterText(find.byKey(const Key('receipt-merchant')), 'Cafe');
    await completeItem(tester);
    await tester.enterText(find.byKey(const Key('receipt-tax')), '10');
    await tester.enterText(find.byKey(const Key('receipt-tip')), '101');
    await tester.ensureVisible(find.byKey(const Key('receipt-total')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('receipt-total'))).data,
      '\$13.45',
    );
    await tester.tap(find.byKey(const Key('receipt-save')));
    await tester.pumpAndSettle();
    expect(find.text('Unable to save. Please try again.'), findsOneWidget);
    expect(find.byType(ManualEntryPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-save')));
    await tester.pumpAndSettle();
    expect(saved!.totalCents, 1345);
    expect(saved!.items.single.categoryId, 'dining');
    expect(saved!.merchant, 'Cafe');
    expect(saved!.paymentMethodId, 'card-1');
    expect(find.byType(ManualEntryPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('빈 품목 추가 시 저장을 막고 삭제하면 다시 활성화한다', (tester) async {
    setSize(tester, const Size(402, 874));
    await openEntry(tester, (_) async {});
    await completeItem(tester);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('receipt-save')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('receipt-add-item')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('receipt-save')))
          .onPressed,
      isNull,
    );
    await tester.ensureVisible(find.byTooltip('Remove item').last);
    await tester.tap(find.byTooltip('Remove item').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('receipt-save')))
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('좁은 화면과 키보드에서도 고정 저장 버튼을 표시한다', (tester) async {
    setSize(tester, const Size(320, 568));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.3),
            viewInsets: EdgeInsets.only(bottom: 180),
          ),
          child: ManualEntryPage(
            date: DateTime(2026, 8, 24),
            onSave: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('receipt-total')),
      160,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('receipt-entry-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-save')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('수동 결제를 기존 API 형식에 맞춰 POST한다', () async {
    late http.Request captured;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('{"id":"transaction-1"}', 201);
      }),
    );
    addTearDown(api.close);
    await TransactionRepository(api).createManual(
      'ledger-1',
      ManualTransaction(
        date: DateTime(2026, 8, 24),
        paymentMethodId: 'card-1',
        merchant: '',
        memo: '',
        taxCents: 10,
        tipCents: 101,
        items: const [
          ManualTransactionItem(
            name: 'Coffee',
            categoryId: 'dining',
            amountCents: 1234,
          ),
        ],
      ),
    );
    expect(captured.method, 'POST');
    expect(captured.url.path, '/ledgers/ledger-1/transactions');
    expect(jsonDecode(captured.body), {
      'transacted_at': '2026-08-24',
      'payment_method_id': 'card-1',
      'merchant': null,
      'memo': null,
      'tax_cents': 10,
      'tip_cents': 101,
      'items': [
        {'name': 'Coffee', 'category_id': 'dining', 'amount_cents': 1234},
      ],
    });
  });
}
