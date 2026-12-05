import 'dart:ui' show Color;

/// 거래 위젯이 데이터 출처와 관계없이 표시할 결제수단이다.
class HomeTransactionMethod {
  const HomeTransactionMethod(this.id, this.name, this.color, {this.previewAsset});
  final String id, name;
  final Color color;
  final String? previewAsset;
}

/// 거래 위젯에 필요한 품목 표시 정보다.
class HomeTransactionItem {
  const HomeTransactionItem(this.name, this.category, this.cents);
  final String name;
  final String? category;
  final int cents;
}

/// API 거래와 예시 거래가 공유하는 화면 표시 모델이다.
class HomeTransactionData {
  const HomeTransactionData({required this.id, required this.merchant, required this.method, required this.cents, required this.itemCount, required this.items, this.memo});
  final String id, merchant;
  final HomeTransactionMethod method;
  final int cents, itemCount;
  final List<HomeTransactionItem> items;
  final String? memo;
}
