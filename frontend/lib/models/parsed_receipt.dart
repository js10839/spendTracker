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
    String categoryId(String label) {
      final normalized = _categoryKey(label);
      for (final entry in categories.entries) {
        if (_categoryKey(entry.value) == normalized) return entry.key;
      }
      // Keep unknown categories unselected so the user can review them.
      return '';
    }

    return ManualTransaction(
      date: DateTime.tryParse(receipt['date'] as String? ?? '') ?? fallbackDate,
      paymentMethodId: paymentMethodId,
      merchant: receipt['merchant'] as String? ?? '',
      items: [
        for (final item in receipt['items'] as List)
          ManualTransactionItem(
            name: item['name'] as String,
            categoryId: categoryId(item['category'] as String),
            amountCents: _cents(item['price']),
          ),
      ],
      taxCents: _cents(receipt['tax']),
      tipCents: _cents(receipt['tip']),
      memo: '',
    );
  }

  static String _categoryKey(String label) {
    final key = label.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return switch (key) {
      'food' => 'grocery',
      'bills' => 'utilitiesbills',
      _ => key,
    };
  }

  static int _cents(Object? value) {
    final amount = num.tryParse(value.toString());
    if (amount == null || !amount.isFinite) {
      throw const FormatException('Invalid receipt amount');
    }
    return (amount * 100).round();
  }
}
