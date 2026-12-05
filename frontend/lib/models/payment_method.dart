/// 수정 후 서버가 반환하는 지갑 결제수단이다.
class PaymentMethod {
  const PaymentMethod({required this.id, required this.name, required this.type, required this.color, this.closingDay});
  final String id, name, type, color;
  final int? closingDay;

  /// 서버 응답을 Wallet에서 사용할 모델로 변환한다.
  factory PaymentMethod.fromJson(Map<String, dynamic> json) => PaymentMethod(id: json['id'] as String, name: json['name'] as String, type: json['type'] as String, color: json['color'] as String, closingDay: json['closing_day'] as int?);
}
