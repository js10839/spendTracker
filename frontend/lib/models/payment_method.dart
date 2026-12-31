// KO: 지갑 결제수단의 ID·이름·유형·색상·마감일과 기본 Cash 식별 규칙을 정의한다. | EN: Defines wallet payment-method IDs, names, types, colors, closing days, and how built-in Cash is identified.

/// Wallet의 Free 한도 안내에 쓰는 카드 수다. 실제 등록 가능 여부는 서버가 판단한다.
const freeCreditCardLimit = 2;

/// 수정 후 서버가 반환하는 지갑 결제수단이다.
class PaymentMethod {
  const PaymentMethod({required this.id, required this.name, required this.type, required this.color, this.closingDay});
  final String id, name, type, color;
  final int? closingDay;

  /// 기본 Cash는 지갑에서 수정하거나 삭제할 수 없다.
  bool get isBuiltInCash => type == 'cash-like' && name.trim().toLowerCase() == 'cash';

  /// 서버 응답을 Wallet에서 사용할 모델로 변환한다.
  factory PaymentMethod.fromJson(Map<String, dynamic> json) => PaymentMethod(id: json['id'] as String, name: json['name'] as String, type: json['type'] as String, color: json['color'] as String, closingDay: json['closing_day'] as int?);
}
