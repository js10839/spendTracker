import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/core/date_only.dart';
import 'package:spending_tracker/data/calendar/http_calendar_data_source.dart';
import 'package:spending_tracker/core/api_client.dart' as legacy;
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/design_system/color_picker.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/design_system/date_picker_sheet.dart';
import 'package:spending_tracker/design_system/scroll_bottom_fade.dart';
import 'package:spending_tracker/design_system/tokens.dart';
import 'package:spending_tracker/models/payment_method.dart';
import 'package:spending_tracker/navigation/income_changes.dart';
import 'package:spending_tracker/navigation/wallet_changes.dart';
import 'package:spending_tracker/wallet/income_form_page.dart';
import 'package:spending_tracker/wallet/wallet_card_form_page.dart';
import 'package:spending_tracker/wallet/wallet_page.dart';

import 'support/calendar_fixtures.dart';

void main() {
  /// 월이나 연도를 움직이기 전에 일자를 1일로 맞춰 월말 보정의 영향을 피한다.
  Future<void> selectWheelDate(WidgetTester tester, DateTime date) async {
    for (final entry in {'day': date.day - 1, 'month': date.month - 1, 'year': date.year - 1900}.entries) {
      final wheel = tester.widget<ListWheelScrollView>(
        find.byKey(Key('date-picker-${entry.key}')),
      );
      (wheel.controller! as FixedExtentScrollController).jumpToItem(entry.value);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('지갑은 추가 순서를 유지하며 신용카드와 현금성 수단을 구분한다', (tester) async {
    final original = PaymentMethodRepository.instance;
    final repository = _OrderedWalletRepository();
    PaymentMethodRepository.instance = repository;
    addTearDown(() => PaymentMethodRepository.instance = original);
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('No payment methods yet'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    repository.available = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Free · 2 / 2 credit cards'), findsOneWidget);
    final positions = ['First credit', 'Second credit', 'Debit', 'Cash'].map((name) => tester.getTopLeft(find.text(name)).dy).toList();
    expect(positions, orderedEquals([...positions]..sort()));
  });

  testWidgets('회원 카드 편집은 유형을 고정하고 저장된 마감일의 사이클을 조회한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = PaymentMethodRepository.instance;
    final oldCalendar = CalendarAccess.instance;
    final repository = _WalletRepository();
    final cycleRequests = <Uri>[];
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/ledgers':
          return http.Response('[{"id":"ledger","name":"Personal"}]', 200);
        case '/ledgers/ledger/income-plans':
          return http.Response('[]', 200);
        case '/ledgers/ledger/calendar':
          cycleRequests.add(request.url);
          if (cycleRequests.length == 1) return http.Response('{}', 503);
          final closingDay = repository.method.closingDay;
          final period = closingDay == 5
              ? calendarJson(start: '2026-11-06', end: '2026-12-05', card: 'id')
              : calendarJson(start: '2026-11-20', end: '2026-12-19', card: 'id');
          return http.Response(jsonEncode(period), 200);
        default:
          return http.Response('{}', 404);
      }
    });
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: client);
    PaymentMethodRepository.instance = repository;
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: HttpCalendarDataSource(api));
    addTearDown(() {
      PaymentMethodRepository.instance = original;
      CalendarAccess.instance = oldCalendar;
      api.close();
      client.close();
    });
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(cycleRequests, isEmpty);
    await tester.tap(find.text('Chase'));
    await tester.pumpAndSettle();
    expect(find.text('Edit a card'), findsOneWidget);
    expect(find.byTooltip('Delete card'), findsOneWidget);
    final fade = find.byType(AppScrollBottomFade);
    expect(fade, findsOneWidget);
    final typeToggle = find.byType(AppSegmentedControl);
    await tester.tap(find.text('Debit · Cash-like'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedControl>(typeToggle).selectedIndex, 0);
    expect(find.text("Can't edit card type"), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Updated Chase');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final retry = find.widgetWithText(TextButton, 'Try again');
    await tester.scrollUntilVisible(retry, 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Nov 6 – Dec 5'), findsOneWidget);
    await tester.ensureVisible(find.text('19'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('19'));
    await tester.pumpAndSettle();
    expect(cycleRequests, hasLength(2));
    final saveButton = find.widgetWithText(AppButton, 'Save');
    await tester.scrollUntilVisible(saveButton, 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final formPosition = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    formPosition.jumpTo(formPosition.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(fade, findsNothing);
    expect(find.ancestor(of: saveButton, matching: find.byType(ListView)), findsOneWidget);
    expect(tester.getRect(saveButton).top - tester.getRect(find.byType(AppColorPicker)).bottom, 16);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(repository.savedName, 'Updated Chase');
    expect(repository.method.closingDay, 19);
    expect(repository.listCount, 2);

    await tester.tap(find.text('Updated Chase'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Nov 20 – Dec 19'), 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Nov 20 – Dec 19'), findsOneWidget);
    expect(cycleRequests, hasLength(3));
    for (final uri in cycleRequests) {
      expect(uri.queryParameters, {
        'payment_method_id': 'id',
        'anchor_date': calendarDateKey(DateTime.now()),
      });
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('카드 추가의 비활성 색상과 화면 높이별 하단 그라데이션을 표시한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = PaymentMethodRepository.instance;
    PaymentMethodRepository.instance = _WalletRepository();
    addTearDown(() => PaymentMethodRepository.instance = original);

    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to wallet'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete card'), findsNothing);
    final fade = find.byType(AppScrollBottomFade);
    expect(fade, findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(402, 1050));
    await tester.pumpAndSettle();
    expect(fade, findsNothing);

    final add = find.widgetWithText(AppButton, 'Add');

    // 콜백과 실제 렌더링 색을 확인해 비활성 상태가 색으로도 구분되게 한다.
    void expectAddState({required bool enabled}) {
      final button = tester.widget<AppButton>(add);
      expect(button.onPressed, enabled ? isNotNull : isNull);
      final surface = tester.widget<Material>(
        find.descendant(of: add, matching: find.byType(Material)),
      );
      final label = tester.widget<Text>(find.descendant(of: add, matching: find.text('Add')));
      expect(surface.color, enabled ? AppTokens.brandPurple : AppTokens.borderSubtle);
      expect(label.style?.color, enabled ? AppTokens.textInverse : AppTokens.textDisabled);
      expect((surface.shape as RoundedRectangleBorder).borderRadius, BorderRadius.circular(AppSpacing.lg));
    }

    expectAddState(enabled: false);
    final name = find.byType(TextField);
    await tester.enterText(name, 'My card');
    await tester.pumpAndSettle();
    expectAddState(enabled: false);
    await tester.tap(find.text('19'));
    await tester.pumpAndSettle();
    expectAddState(enabled: true);
    await tester.enterText(name, ' ');
    await tester.pumpAndSettle();
    expectAddState(enabled: false);

    await tester.binding.setSurfaceSize(const Size(375, 640));
    await tester.pumpAndSettle();
    expect(fade, findsOneWidget);

    await tester.tap(find.text('Debit · Cash-like'));
    await tester.pumpAndSettle();
    expect(fade, findsNothing);
    expect(find.ancestor(of: add, matching: find.byType(ListView)), findsNothing);
    expectAddState(enabled: false);
    await tester.enterText(name, 'My debit');
    await tester.pumpAndSettle();
    expectAddState(enabled: true);

    await tester.tap(find.text('Credit card'));
    await tester.pumpAndSettle();
    expect(fade, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('신용카드 한도에 도달하면 추가를 누르는 즉시 시트를 열고 Debit은 추가할 수 있다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final methods = <Map<String, Object?>>[
      {'id': 'first', 'name': 'First credit', 'type': 'credit', 'closing_day': 5, 'color': '#5A8BFC'},
      {'id': 'second', 'name': 'Second credit', 'type': 'credit', 'closing_day': 15, 'color': '#5AD4FC'},
    ];
    final posts = <Map<String, dynamic>>[];
    final api = legacy.ApiClient(
      baseUri: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((request) async {
        expect(request.url.path, '/users/me/payment-methods');
        if (request.method == 'GET') return http.Response(jsonEncode(methods), 200);
        expect(request.method, 'POST');
        final method = jsonDecode(request.body) as Map<String, dynamic>;
        posts.add(method);
        final created = {'id': 'new-debit', ...method};
        methods.add(created);
        return http.Response(jsonEncode(created), 201);
      }),
    );
    final original = PaymentMethodRepository.instance;
    PaymentMethodRepository.instance = ApiPaymentMethodRepository(api);
    addTearDown(() {
      PaymentMethodRepository.instance = original;
      api.shared.close();
    });

    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    final open = find.text('Add to wallet');
    final sheetTitle = find.text('Track more cards with Pro');
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(sheetTitle, findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(posts, isEmpty);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(open, findsOneWidget);
    expect(sheetTitle, findsNothing);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.text('See Pro'));
    await tester.pumpAndSettle();
    expect(sheetTitle, findsNothing);
    expect(find.text('Coming soon'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(open);
    await tester.pumpAndSettle();
    final sheetRoute = ModalRoute.of(tester.element(sheetTitle))!;
    var sheetRemoved = false;
    unawaited(sheetRoute.completed.then((_) => sheetRemoved = true));
    final debitAction = find.text('Add a debit card');
    await tester.tap(debitAction);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final form = find.byType(WalletCardFormPage);
    final formRoute = ModalRoute.of(tester.element(form))!;
    expect(formRoute.animation?.status, AnimationStatus.forward);
    expect(sheetRoute.animation?.status, AnimationStatus.completed);
    expect(sheetRemoved, isFalse);
    await tester.pumpAndSettle();
    expect(sheetRemoved, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(open, findsOneWidget);
    expect(sheetTitle, findsNothing);

    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(debitAction);
    await tester.pumpAndSettle();
    expect(find.text('Statement closing date'), findsNothing);
    expect(posts, isEmpty);
    await tester.enterText(find.byType(TextField), 'New debit');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Add'));
    await tester.pumpAndSettle();
    expect(posts.single, containsPair('type', 'cash-like'));
    expect(find.text('New debit'), findsOneWidget);
    expect(find.text('Free · 2 / 2 credit cards'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final limitReached in [true, false]) {
    testWidgets('신용카드 한도 응답에만 Pro 시트를 연다 ($limitReached)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final methods = <Map<String, Object?>>[
        {'id': 'first', 'name': 'First credit', 'type': 'credit', 'closing_day': 5, 'color': '#5A8BFC'},
      ];
      final posts = <Map<String, dynamic>>[];
      final api = legacy.ApiClient(
        baseUri: Uri.parse('https://example.com'),
        accessToken: () => 'token',
        client: MockClient((request) async {
          expect(request.url.path, '/users/me/payment-methods');
          if (request.method == 'GET') return http.Response(jsonEncode(methods), 200);
          expect(request.method, 'POST');
          final card = jsonDecode(request.body) as Map<String, dynamic>;
          posts.add(card);
          if (card['type'] == 'credit') {
            return http.Response(
              jsonEncode({'detail': limitReached ? 'CREDIT_CARD_LIMIT_REACHED' : 'OTHER_CONFLICT'}),
              409,
            );
          }
          final created = {'id': 'new-debit', ...card, 'closing_day': null};
          methods.add(created);
          return http.Response(jsonEncode(created), 201);
        }),
      );
      final original = PaymentMethodRepository.instance;
      PaymentMethodRepository.instance = ApiPaymentMethodRepository(api);
      addTearDown(() {
        PaymentMethodRepository.instance = original;
        api.shared.close();
      });

      await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
      await tester.pumpAndSettle();
      expect(find.text('Free · 1 / 2 credit cards'), findsOneWidget);
      await tester.tap(find.text('Add to wallet'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'New card');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('19'));
      await tester.tap(find.text('19'));
      await tester.pumpAndSettle();

      final add = find.widgetWithText(AppButton, 'Add');
      await tester.scrollUntilVisible(add, 120, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      final sheetTitle = find.text('Track more cards with Pro');
      expect(posts.single, containsPair('closing_day', 19));
      expect(sheetTitle, limitReached ? findsOneWidget : findsNothing);
      expect(find.text('Unable to save. Please try again.'), limitReached ? findsNothing : findsOneWidget);
      if (!limitReached) return;

      expect(find.text('2 / 2 credit cards on Free'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(sheetTitle, findsNothing);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(sheetTitle, findsNothing);

      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(posts, hasLength(3));
      expect(posts, everyElement(equals(posts.first)));
      await tester.tap(find.text('See Pro'));
      await tester.pumpAndSettle();
      expect(sheetTitle, findsNothing);
      expect(find.text('Coming soon'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      final debitToggle = find.text('Debit · Cash-like');
      await tester.scrollUntilVisible(debitToggle, -120, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(debitToggle);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(posts.last, containsPair('type', 'cash-like'));
      expect(posts.last, containsPair('name', 'New card'));
      expect(find.text('New card'), findsOneWidget);
      expect(find.text('Free · 1 / 2 credit cards'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('게스트 지갑은 빈 결제수단을 표시하고 추가 전에 가입을 안내한다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: false)));
    await tester.pumpAndSettle();
    expect(find.text('No payment methods yet'), findsOneWidget);
    expect(find.text('Free · 0 / 2 credit cards'), findsOneWidget);
    expect(find.text('Chase Sapphire'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    await tester.tap(find.text('Add to wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account to save'), findsOneWidget);
    expect(find.text('Add a card'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('No payment methods yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('수입 금액의 접두사는 입력 전후에 계속 표시되고 자리도 유지된다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: IncomeFormPage(onSave: null)));
    final prefix = find.text('+\$');
    final opacity = find.descendant(
      of: find.byType(InputDecorator),
      matching: find.ancestor(of: prefix, matching: find.byType(AnimatedOpacity)),
    );
    final amount = find.byType(EditableText);
    final initialOffset = tester.getTopLeft(amount);
    expect(find.text('0.00'), findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.getTopLeft(prefix).dx, tester.getTopLeft(find.text('How much came in?')).dx);

    await tester.enterText(find.byType(TextField), '24.50');
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(amount).controller.text, '24.50');
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.getTopLeft(amount), initialOffset);

    await tester.enterText(find.byType(TextField), '');
    tester.widget<EditableText>(amount).focusNode.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('0.00'), findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.getTopLeft(amount), initialOffset);
  });

  testWidgets('Weekly는 Payday만 표시하고 오늘 입금일과 정기 급여일을 따로 보낸다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldWallet = PaymentMethodRepository.instance;
    final oldCalendar = CalendarAccess.instance;
    final records = <Map<String, dynamic>>[];
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
      if (request.url.path == '/ledgers') return http.Response('[{"id":"ledger","name":"Personal"}]', 200);
      if (request.url.path == '/ledgers/ledger/income-records' && request.method == 'POST') {
        records.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 201);
      }
      if (request.url.path == '/ledgers/ledger/income-plans') {
        return http.Response(records.isEmpty ? '[]' : '[{"id":"paycheck","income_type":"paycheck","frequency":"weekly","expected_amount_cents":240000,"next_expected_date":"2026-12-25","adjusted_expected_date":"2026-12-24"}]', 200);
      }
      return http.Response('Not found', 404);
    }));
    PaymentMethodRepository.instance = _WalletRepository();
    final calendarSource = FakeCalendarDataSource();
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: calendarSource);
    addTearDown(() { PaymentMethodRepository.instance = oldWallet; CalendarAccess.instance = oldCalendar; api.close(); });

    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    final received = calendarDate(DateTime.now());
    final expected = received.add(const Duration(days: 1));
    await tester.tap(find.text('Add income'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete income'), findsNothing);
    expect(find.text('Refund'), findsNothing);
    await tester.enterText(find.byType(TextField), '2400.00');
    await tester.tap(find.text('From'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AppInput), matching: find.byType(TextField)), 'Acme');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDatePickerSheet), findsOneWidget);
    expect(find.text('When does it come in?'), findsOneWidget);
    final done = find.byKey(const Key('date-picker-done'));
    await selectWheelDate(tester, DateTime(received.year + 1, 1, 1));
    expect(tester.widget<InkWell>(done).onTap, isNull);
    final priorDate = DateTime(received.year, received.month - 1);
    await selectWheelDate(tester, priorDate);
    expect(tester.widget<InkWell>(done).onTap, isNotNull);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final priorLabel = MaterialLocalizations.of(tester.element(find.text('Date'))).formatMediumDate(priorDate);
    expect(find.text(priorLabel), findsOneWidget);
    expect(calendarSource.requests, isEmpty);

    await tester.drag(find.byType(ListView), const Offset(0, -160));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(find.text('Which day do you get paid?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedControl>(find.byType(AppSegmentedControl)).selectedIndex, 3);
    expect(records, isEmpty);

    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Payday'), findsOneWidget);
    expect(find.text('Date'), findsNothing);
    expect(find.text(priorLabel), findsNothing);
    expect(tester.widget<AppSegmentedControl>(find.byType(AppSegmentedControl)).selectedIndex, 2);

    await tester.drag(find.byType(ListView), const Offset(0, 160));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payday'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('payday-weekday-${expected.weekday}')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(records.single, containsPair('frequency', 'weekly'));
    expect(records.single, containsPair('received_at', calendarDateKey(received)));
    expect(records.single, containsPair('expected_date', calendarDateKey(expected)));
    expect(records.single, containsPair('amount_cents', 240000));
    expect(records.single, containsPair('from_name', 'Acme'));
    final amount = find.text('+\$2,400');
    final subtitle = find.text('Weekly · Thu 12/24');
    final row = find.ancestor(of: subtitle, matching: find.byType(InkWell)).first;
    final symbol = find.descendant(of: row, matching: find.text('\$'));
    final swatch = find.ancestor(of: symbol, matching: find.byType(Container)).first;
    final title = find.descendant(of: row, matching: find.text('Paycheck'));
    final arrow = find.descendant(of: row, matching: find.byIcon(Icons.chevron_right));
    final arrowSlot = find.ancestor(of: arrow, matching: find.byType(SizedBox)).first;
    expect(tester.widget<Text>(symbol).style?.fontSize, 14);
    expect(tester.widget<Text>(symbol).style?.fontWeight, FontWeight.w600);
    expect(tester.getSize(swatch), const Size(44, 30));
    expect(tester.getRect(title).left - tester.getRect(swatch).right, 16);
    expect(tester.getSize(arrowSlot), const Size(11, 25));
    expect(tester.getRect(arrowSlot).left - tester.getRect(amount).right, 8);
    expect(tester.getRect(arrowSlot).right, tester.getRect(row).right);
    expect(tester.takeException(), isNull);
  });

  testWidgets('지갑 급여 편집은 기존 일정을 채우고 서버의 급여 규칙만 수정한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldWallet = PaymentMethodRepository.instance;
    final oldCalendar = CalendarAccess.instance;
    final updates = <Map<String, dynamic>>[];
    var deleted = false;
    var deleteRequests = 0;
    final plan = <String, Object?>{
      'id': 'salary',
      'income_type': 'paycheck',
      'frequency': 'weekly',
      'expected_amount_cents': 240075,
      'next_expected_date': '2026-12-25',
      'adjusted_expected_date': '2026-12-24',
      'from_name': 'Acme Inc.',
      'memo': 'Year-end paycheck',
    };
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
      if (request.url.path == '/ledgers') return http.Response('[{"id":"ledger","name":"Personal"}]', 200);
      if (request.method == 'GET' && request.url.path == '/ledgers/ledger/income-plans') {
        return http.Response(jsonEncode(deleted ? [] : [plan]), 200);
      }
      expect(request.url.path, '/ledgers/ledger/income-plans/salary');
      if (request.method == 'DELETE') {
        expect(request.headers['Authorization'], 'Bearer token');
        deleteRequests++;
        // 첫 요청의 삭제는 처리됐지만 실패 응답을 받은 상황을 재현한다.
        if (deleted) return http.Response('{}', 404);
        deleted = true;
        return http.Response('{}', 503);
      }
      expect(request.method, 'PUT');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      updates.add(body);
      if (updates.length == 1) return http.Response('{}', 503);
      plan['expected_amount_cents'] = body['expected_amount_cents'];
      plan['next_expected_date'] = body['expected_date'];
      return http.Response(jsonEncode(plan), 200);
    }));
    PaymentMethodRepository.instance = _WalletRepository();
    final calendarSource = FakeCalendarDataSource();
    CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api), dataSource: calendarSource);
    addTearDown(() {
      PaymentMethodRepository.instance = oldWallet;
      CalendarAccess.instance = oldCalendar;
      api.close();
    });

    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Weekly · Thu 12/24'), findsOneWidget);
    await tester.tap(find.text('Paycheck'));
    await tester.pumpAndSettle();
    expect(find.text('Edit an income'), findsOneWidget);
    expect(find.byType(AppBottomNavigation), findsNothing);
    expect(find.text('Every Friday'), findsOneWidget);
    expect(find.text('Acme Inc.'), findsOneWidget);
    expect(find.text('Year-end paycheck'), findsOneWidget);
    expect(find.text('Cashback'), findsNothing);
    expect(tester.widget<AppSegmentedControl>(find.byType(AppSegmentedControl)).selectedIndex, 2);
    final amount = find.byType(TextField);
    expect(tester.widget<TextField>(amount).controller!.text, '2400.75');

    await tester.enterText(amount, '2450.50');
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to save income. Please try again.'), findsOneWidget);
    expect(tester.widget<TextField>(amount).controller!.text, '2450.50');
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();

    expect(updates, List.filled(2, {
      'expected_amount_cents': 245050,
      'expected_date': '2026-12-25',
      'frequency': 'weekly',
      'from_name': 'Acme Inc.',
      'memo': 'Year-end paycheck',
    }));
    expect(find.text('Edit an income'), findsNothing);
    expect(find.text('+\$2,450.50'), findsOneWidget);

    await tester.tap(find.text('Paycheck'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payday'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('payday-weekday-7')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Every Sunday'), findsOneWidget);
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(updates.last['expected_date'], '2026-12-27');

    await tester.tap(find.text('Paycheck'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Irregular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Irregular'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDatePickerSheet), findsOneWidget);
    await selectWheelDate(tester, DateTime(2027, 1, 1));
    final done = find.byKey(const Key('date-picker-done'));
    expect(tester.widget<InkWell>(done).onTap, isNotNull);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save income'));
    await tester.pumpAndSettle();
    expect(updates.last['frequency'], 'once');
    expect(updates.last['expected_date'], '2027-01-01');
    final revision = incomeRevision.value;
    await tester.tap(find.text('Paycheck'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete income'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this income?'), findsOneWidget);
    expect(find.text(r'Acme Inc. +$2,450.50'), findsOneWidget);
    expect(find.text('Future paydays will stop. Past paychecks stay in your history.'), findsOneWidget);
    expect(deleted, isFalse);
    await tester.tap(find.text('Yes, delete'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
    expect(incomeRevision.value, revision);
    expect(find.text('Unable to delete this income. Please try again.'), findsOneWidget);
    await tester.tap(find.text('Yes, delete'));
    await tester.pumpAndSettle();
    expect(deleteRequests, 2);
    expect(incomeRevision.value, revision + 1);
    expect(find.text('No upcoming income'), findsOneWidget);
    expect(find.text('Edit an income'), findsNothing);
    expect(calendarSource.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });


  testWidgets('카드 삭제는 취소와 실패 시 지갑을 유지하고 성공한 후 갱신한다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final old = PaymentMethodRepository.instance;
    const walletPath = '/users/me/payment-methods';
    final successfulDelete = Completer<http.Response>();
    var deleteCalls = 0;
    var archived = false;
    final api = legacy.ApiClient(
      baseUri: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((request) async {
        if (request.method == 'GET' && request.url.path == walletPath) {
          return http.Response(jsonEncode([
            if (!archived)
              {'id': 'debit', 'name': 'Everyday Debit', 'type': 'cash-like', 'color': '#5AD4FC'},
            {'id': 'cash', 'name': 'Cash', 'type': 'cash-like', 'color': '#FCA05A'},
          ]), 200);
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '$walletPath/debit');
        expect(request.headers['Authorization'], 'Bearer token');
        deleteCalls++;
        if (deleteCalls == 1) return http.Response('{}', 503);
        final response = await successfulDelete.future;
        archived = true;
        return response;
      }),
    );
    PaymentMethodRepository.instance = ApiPaymentMethodRepository(api);
    addTearDown(() {
      PaymentMethodRepository.instance = old;
      api.shared.close();
    });

    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    final delete = find.byTooltip('Delete card');
    expect(delete, findsNothing);
    final revision = walletRevision.value;
    await tester.tap(find.text('Everyday Debit'));
    await tester.pumpAndSettle();
    expect(delete, findsOneWidget);
    final trash = find.descendant(of: delete, matching: find.byType(AppTrashIcon));
    expect(tester.getSize(trash), const Size(16, 17));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete this card?'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppMessageDialog), matching: find.text('Everyday Debit')),
      findsOneWidget,
    );
    expect(find.byType(AppDestructiveWarningBadge), findsOneWidget);
    await tester.tap(find.text('No, keep it'));
    await tester.pumpAndSettle();
    expect(deleteCalls, 0);
    expect(walletRevision.value, revision);
    expect(find.text('Edit a card'), findsOneWidget);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, delete'));
    await tester.pumpAndSettle();
    expect(deleteCalls, 1);
    expect(walletRevision.value, revision);
    expect(find.text('Unable to delete this card. Please try again.'), findsOneWidget);
    await tester.tap(find.text('Yes, delete'));
    await tester.pumpAndSettle();
    expect(find.text('Deleting…'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Deleting…'), findsOneWidget);
    expect(deleteCalls, 2);
    successfulDelete.complete(http.Response('', 204));
    await tester.pumpAndSettle();
    expect(walletRevision.value, revision + 1);
    expect(find.text('Wallet'), findsWidgets);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Everyday Debit'), findsNothing);
    expect(find.text('Edit a card'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('게스트 지갑은 예정 수입을 비우고 입력 전에 가입을 안내한다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: false)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add income'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming income'), findsOneWidget);
    expect(find.text('Paycheck'), findsNothing);
    await tester.tap(find.text('Add income'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account to save'), findsOneWidget);
    expect(find.byType(IncomeFormPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _OrderedWalletRepository extends _WalletRepository {
  bool available = false;

  @override
  Future<List<PaymentMethod>> listPaymentMethods() async {
    if (!available) throw StateError('Wallet unavailable');
    return const [
      PaymentMethod(id: 'cash', name: 'Cash', type: 'cash-like', color: '#FCA05A'),
      PaymentMethod(id: 'first', name: 'First credit', type: 'credit', closingDay: 5, color: '#5A8BFC'),
      PaymentMethod(id: 'debit', name: 'Debit', type: 'cash-like', color: '#FC5B9C'),
      PaymentMethod(id: 'second', name: 'Second credit', type: 'credit', closingDay: 15, color: '#5AD4FC'),
    ];
  }
}

class _WalletRepository implements PaymentMethodRepository {
  @override
  Future<void> archivePaymentMethod(String paymentMethodId) => throw UnimplementedError();

  PaymentMethod method = const PaymentMethod(id: 'id', name: 'Chase', type: 'credit', closingDay: 5, color: '#5A8BFC');
  int listCount = 0;
  String? savedName;

  @override
  Future<List<PaymentMethod>> listPaymentMethods() async { listCount++; return [method]; }
  @override
  Future<PaymentMethod> updatePaymentMethod({required String paymentMethodId, String? name, int? closingDay, bool clearClosingDay = false, String? color}) async {
    savedName = name;
    return method = PaymentMethod(id: paymentMethodId, name: name!, type: 'credit', closingDay: closingDay, color: color!);
  }
  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) => throw UnimplementedError();
  @override
  Future<void> createCashLike({required String name, required String color}) => throw UnimplementedError();
}
