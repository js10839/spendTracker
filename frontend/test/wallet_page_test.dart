import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/wallet/wallet_page.dart';

void main() {
  testWidgets('지갑은 추가 순서를 유지하며 신용카드와 현금성 수단을 구분한다', (tester) async {
    final original = PaymentMethodRepository.instance;
    PaymentMethodRepository.instance = _OrderedWalletRepository();
    addTearDown(() => PaymentMethodRepository.instance = original);
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Free · 2 / 2 credit cards'), findsOneWidget);
    final positions = ['First credit', 'Second credit', 'Debit', 'Cash'].map((name) => tester.getTopLeft(find.text(name)).dy).toList();
    expect(positions, orderedEquals([...positions]..sort()));
  });

  testWidgets('회원 카드 수정은 서버에 전달하고 목록을 다시 조회한다', (tester) async {
    final original = PaymentMethodRepository.instance;
    final repository = _WalletRepository();
    PaymentMethodRepository.instance = repository;
    addTearDown(() => PaymentMethodRepository.instance = original);
    await tester.pumpWidget(const MaterialApp(home: WalletPage(isMember: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chase'));
    await tester.pumpAndSettle();
    expect(find.text('Edit a card'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Updated Chase');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.savedName, 'Updated Chase');
    expect(repository.listCount, 2);
    expect(find.text('Updated Chase'), findsOneWidget);
  });
  testWidgets('게스트 지갑에 예시 결제수단을 보여주고 새 현금성 수단을 추가한다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: WalletPage(isMember: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chase Sapphire'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    await tester.tap(find.text('Add to wallet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Debit · Cash-like'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My debit');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('My debit'), findsOneWidget);
    expect(tester.getTopLeft(find.text('My debit', skipOffstage: false)).dy, lessThan(tester.getTopLeft(find.text('Cash', skipOffstage: false)).dy));
  });
}

class _OrderedWalletRepository extends _WalletRepository {
  @override
  Future<List<PaymentMethod>> listPaymentMethods() async => const [
    PaymentMethod(id: 'cash', name: 'Cash', type: 'cash-like', color: '#FCA05A'),
    PaymentMethod(id: 'first', name: 'First credit', type: 'credit', closingDay: 5, color: '#5A8BFC'),
    PaymentMethod(id: 'debit', name: 'Debit', type: 'cash-like', color: '#FC5B9C'),
    PaymentMethod(id: 'second', name: 'Second credit', type: 'credit', closingDay: 15, color: '#5AD4FC'),
  ];
}

class _WalletRepository implements PaymentMethodRepository {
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
