import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/core/api_client.dart';
import 'package:spending_tracker/data/payment_methods/payment_method_repository.dart';
import 'package:spending_tracker/onboarding/onboarding_card_color.dart';

void main() {
  test('지갑 목록을 인증하여 조회하고 응답을 변환한다', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/users/me/payment-methods');
      expect(request.headers['authorization'], 'Bearer token');
      return http.Response('[{"id":"cash-id","name":"Cash","type":"cash-like","closing_day":null,"color":"#FCA05A"}]', 200);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    final methods = await repository.listPaymentMethods();
    expect(methods.single.name, 'Cash');
    expect(methods.single.closingDay, isNull);
  });

  test('현금성 결제수단을 마감일 없이 생성한다', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/users/me/payment-methods');
      expect(request.headers['authorization'], 'Bearer token');
      expect(jsonDecode(request.body), {'name': 'Debit', 'type': 'cash-like', 'color': '#117ACA'});
      return http.Response('{"id":"debit","name":"Debit","type":"cash-like","closing_day":null,"color":"#117ACA"}', 201);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    await repository.createCashLike(name: 'Debit', color: '#117ACA');
  });
  test('색상 수정 API에 인증 토큰을 전달하고 서버 응답을 반환한다', () async {
    final client = MockClient((request) async {
      expect(request.method, 'PATCH');
      expect(request.url.path, '/users/me/payment-methods/card-id');
      expect(request.headers['authorization'], 'Bearer token');
      expect(jsonDecode(request.body), {'color': '#117ACA'});
      return http.Response('{"id":"card-id","name":"Chase","type":"credit","closing_day":15,"color":"#117ACA"}', 200);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    final result = await repository.updatePaymentMethod(paymentMethodId: 'card-id', color: '#117ACA');
    expect(result.id, 'card-id');
    expect(result.color, '#117ACA');
    expect(result.closingDay, 15);
  });

  test('이름·마감일·색상을 한 번의 PATCH로 저장한다', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/users/me/payment-methods/card-id');
      expect(jsonDecode(request.body), {'name': 'Daily', 'closing_day': 20, 'color': '#117ACA'});
      return http.Response('{"id":"card-id","name":"Daily","type":"credit","closing_day":20,"color":"#117ACA"}', 200);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    final result = await repository.updatePaymentMethod(paymentMethodId: 'card-id', name: 'Daily', closingDay: 20, color: '#117ACA');
    expect(calls, 1);
    expect(result.name, 'Daily');
    expect(result.closingDay, 20);
  });

  test('마감일 비우기는 closing_day를 명시적으로 null로 보낸다', () async {
    final client = MockClient((request) async {
      expect(jsonDecode(request.body), {'closing_day': null});
      return http.Response('{"id":"cash-id","name":"Cash","type":"cash-like","closing_day":null,"color":"#FCA05A"}', 200);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    final result = await repository.updatePaymentMethod(paymentMethodId: 'cash-id', clearClosingDay: true);
    expect(result.closingDay, isNull);
  });

  test('색상 수정 실패는 HTTP 상태를 호출자에게 전달한다', () async {
    final client = MockClient((_) async => http.Response('{"detail":"The default Cash color cannot be changed"}', 422));
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    await expectLater(repository.updatePaymentMethod(paymentMethodId: 'cash-id', color: '#117ACA'), throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 422)));
  });

  test('카드 API에 인증 토큰과 실제 요청 형식을 전달한다', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/users/me/payment-methods');
      expect(request.headers['authorization'], 'Bearer token');
      expect(jsonDecode(request.body), {'name': 'Chase', 'type': 'credit', 'closing_day': 15, 'color': '#117ACA'});
      return http.Response('{"id":"card","name":"Chase","type":"credit","closing_day":15,"color":"#117ACA"}', 201);
    });
    final repository = ApiPaymentMethodRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'token', client: client));
    await repository.createCreditCard(name: 'Chase', closingDay: 15, color: onboardingCardColor('Chase'));
  });

  test('은행별 색상은 승인된 공통 토큰을 사용한다', () {
    expect(onboardingCardColor('Chase'), '#117ACA');
    expect(onboardingCardColor('Amex'), '#4FB3EA');
    expect(onboardingCardColor('Capital One'), '#004977');
    expect(onboardingCardColor('Citi'), '#00A3A1');
    expect(onboardingCardColor('Discover'), '#FF6000');
    expect(onboardingCardColor('Apple Card'), '#F6F7F6');
    expect(onboardingCardColor('Bank of America'), '#E31837');
    expect(onboardingCardColor('Wells Fargo'), '#FFCD41');
    expect(onboardingCardColor('Mastercard'), '#F79E1B');
    expect(onboardingCardColor('US Bank'), '#0C2074');
    expect(onboardingCardColor('My card'), '#EBEEEC');
  });
}
