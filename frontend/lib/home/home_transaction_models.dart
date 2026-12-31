// KO: 홈 거래 목록에 전달하는 결제수단, 거래, 품목의 표시용 데이터를 정의한다. | EN: Defines the payment method, transaction, and item view data consumed by the Home transaction list.

import 'dart:ui' show Color;

/// 거래 위젯이 데이터 출처와 관계없이 표시할 결제수단이다.
class HomeTransactionMethod {
  const HomeTransactionMethod(this.id, this.name, this.color);
  final String id, name;
  final Color color;
}

/// 거래 위젯에 필요한 품목 표시 정보다.
class HomeTransactionItem {
  const HomeTransactionItem(this.id, this.name, this.category, this.cents);
  final String id, name;
  final String? category;
  final int cents;
}

/// 홈 거래의 화면 표시 모델이다.
class HomeTransactionData {
  const HomeTransactionData({required this.id, required this.merchant, required this.method, required this.cents, required this.itemCount, required this.items, this.memo});
  final String id, merchant;
  final HomeTransactionMethod method;
  final int cents, itemCount;
  final List<HomeTransactionItem> items;
  final String? memo;
}
