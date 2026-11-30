import '../../core/api_client.dart';
import '../../api/api_client.dart' as transport;

/// 수정 후 서버가 반환하는 지갑 결제수단이다.
class PaymentMethod {
  const PaymentMethod({required this.id, required this.name, required this.type, required this.color, this.closingDay});
  final String id, name, type, color;
  final int? closingDay;

  /// 서버 응답을 Wallet에서 사용할 모델로 변환한다.
  factory PaymentMethod.fromJson(Map<String, dynamic> json) => PaymentMethod(id: json['id'] as String, name: json['name'] as String, type: json['type'] as String, color: json['color'] as String, closingDay: json['closing_day'] as int?);
}

/// 결제수단 저장을 화면에서 분리한다.
abstract class PaymentMethodRepository {
  static PaymentMethodRepository instance = const UnconfiguredPaymentMethodRepository();

  /// 신용카드 한 장을 현재 사용자의 지갑에 저장한다.
  Future<void> createCreditCard({required String name, required int closingDay, required String color});

  /// 사용자 소유의 결제수단을 조회한다.
  Future<List<PaymentMethod>> listPaymentMethods();

  /// 마감일이 없는 현금성 결제수단을 추가한다.
  Future<void> createCashLike({required String name, required String color});

  /// 변경된 필드만 저장한다. 마감일을 명시적으로 비우려면 clearClosingDay를 사용한다.
  Future<PaymentMethod> updatePaymentMethod({required String paymentMethodId, String? name, int? closingDay, bool clearClosingDay = false, String? color});
}

/// API가 설정되지 않은 경우 저장 오류를 전달한다.
class UnconfiguredPaymentMethodRepository implements PaymentMethodRepository {
  const UnconfiguredPaymentMethodRepository();

  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) async => throw StateError('API is not configured');

  @override
  Future<List<PaymentMethod>> listPaymentMethods() async => throw StateError('API is not configured');

  @override
  Future<void> createCashLike({required String name, required String color}) async => throw StateError('API is not configured');

  @override
  Future<PaymentMethod> updatePaymentMethod({required String paymentMethodId, String? name, int? closingDay, bool clearClosingDay = false, String? color}) async => throw StateError('API is not configured');
}

/// 인증된 FastAPI 요청으로 신용카드를 저장한다.
class ApiPaymentMethodRepository implements PaymentMethodRepository {
  const ApiPaymentMethodRepository(this.api);
  final ApiClient api;

  @override
  Future<void> createCreditCard({required String name, required int closingDay, required String color}) async {
    await api.post('/users/me/payment-methods', body: {'name': name, 'type': 'credit', 'closing_day': closingDay, 'color': color});
  }

  @override
  /// 지갑 목록 응답을 화면과 독립적인 모델로 변환한다.
  Future<List<PaymentMethod>> listPaymentMethods() async {
    try {
      final result = await api.shared.getJson(['users', 'me', 'payment-methods']);
      if (result is! List) throw const FormatException('Expected a JSON list');
      return result.map((item) => PaymentMethod.fromJson(item as Map<String, dynamic>)).toList();
    } on transport.ApiException catch (error) {
      throw ApiException(error.statusCode);
    } on transport.MissingAccessTokenException {
      throw StateError('Authentication required');
    }
  }

  @override
  /// 현금성 수단은 서버 계약에 따라 마감일 없이 저장한다.
  Future<void> createCashLike({required String name, required String color}) async {
    await api.post('/users/me/payment-methods', body: {'name': name, 'type': 'cash-like', 'color': color});
  }

  @override
  /// 한 번의 PATCH로 지갑 항목을 수정하고 서버가 확정한 값을 반환한다.
  Future<PaymentMethod> updatePaymentMethod({required String paymentMethodId, String? name, int? closingDay, bool clearClosingDay = false, String? color}) async {
    if (clearClosingDay && closingDay != null) throw ArgumentError('Cannot both set and clear closingDay');
    final body = <String, Object?>{
      'name': ?name,
      if (closingDay != null || clearClosingDay) 'closing_day': closingDay,
      'color': ?color,
    };
    try {
      final result = await api.shared.patchJson(['users', 'me', 'payment-methods', paymentMethodId], body: body);
      if (result is! Map<String, dynamic>) throw const FormatException('Expected a JSON object');
      final method = PaymentMethod.fromJson(result);
      if (method.id != paymentMethodId) throw const FormatException('Unexpected payment method');
      return method;
    } on transport.ApiException catch (error) {
      throw ApiException(error.statusCode);
    } on transport.MissingAccessTokenException {
      throw StateError('Authentication required');
    }
  }
}
