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
