// KO: 영수증 파싱 API가 반환하는 가게, 거래 정보, 품목과 카테고리를 검토 화면에서 쓸 형태로 담는다. | EN: Represents the parsed merchant, transaction details, items, and categories returned for receipt review.

import '../data/categories/category_lookup.dart';
import 'manual_transaction.dart';

class ParsedReceipt {
  const ParsedReceipt(this.receipt);
  final Map<String, dynamic> receipt;

  int? get totalCents =>
      receipt['total'] == null ? null : _cents(receipt['total']);

  ManualTransaction toTransaction({
    required DateTime fallbackDate,
    required Map<String, String> categories,
    String paymentMethodId = '',
  }) {
    return ManualTransaction(
      date: DateTime.tryParse(receipt['date'] as String? ?? '') ?? fallbackDate,
      paymentMethodId: paymentMethodId,
      merchant: receipt['merchant'] as String? ?? '',
      items: [
        for (final item in receipt['items'] as List)
          ManualTransactionItem(
            name: item['name'] as String,
            // 서버에 없는 카테고리는 검토 화면에서 직접 고르게 한다.
            categoryId: categoryIdForName(categories, item['category'] as String) ?? '',
            amountCents: _cents(item['price']),
          ),
      ],
      taxCents: _cents(receipt['tax']),
      tipCents: _cents(receipt['tip']),
      memo: '',
    );
  }

  static int _cents(Object? value) {
    final amount = num.tryParse(value.toString());
    if (amount == null || !amount.isFinite) {
      throw const FormatException('Invalid receipt amount');
    }
    return (amount * 100).round();
  }
}
