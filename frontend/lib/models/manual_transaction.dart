// KO: 수동·영수증 거래 저장에 쓰는 거래와 품목 데이터를 정의하고 금액은 정수 센트로 보관한다. | EN: Defines expense and item data for manual and receipt-based saves, storing money in integer cents.

import '../core/date_only.dart';

/// 수동 입력과 영수증 수정 폼의 확정된 값. 금액은 센트로 보관한다.
class ManualTransaction {
  const ManualTransaction({
    required this.date,
    required this.paymentMethodId,
    required this.merchant,
    required this.items,
    required this.taxCents,
    required this.tipCents,
    required this.memo,
  });

  final DateTime date;
  final String paymentMethodId, merchant, memo;
  final List<ManualTransactionItem> items;
  final int taxCents, tipCents;

  int get totalCents =>
      items.fold(0, (sum, item) => sum + item.amountCents) +
      taxCents +
      tipCents;

  Map<String, Object?> toJson() => {
    'transacted_at': calendarDateKey(date),
    'payment_method_id': paymentMethodId,
    'merchant': merchant.isEmpty ? null : merchant,
    'memo': memo.isEmpty ? null : memo,
    'tax_cents': taxCents,
    'tip_cents': tipCents,
    'items': [for (final item in items) item.toJson()],
  };
}

class ManualTransactionItem {
  const ManualTransactionItem({
    this.id,
    required this.name,
    required this.categoryId,
    required this.amountCents,
  });

  /// 수정 시 기존 품목의 ID를 유지하고 새 품목은 null로 전달한다.
  final String? id;
  final String name, categoryId;
  final int amountCents;

  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'name': name,
    'category_id': categoryId,
    'amount_cents': amountCents,
  };
}
