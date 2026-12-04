import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../api/api_client.dart';
import '../transactions/manual_transaction.dart';

class ReceiptImageTooLarge implements Exception {}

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

class ReceiptRepository {
  const ReceiptRepository(this.api);
  static ReceiptRepository? instance;
  final ApiClient api;

  Future<ParsedReceipt> parse(XFile image) async {
    const maxBytes = 10 * 1024 * 1024;
    if (await image.length() > maxBytes) throw ReceiptImageTooLarge();
    final bytes = await image.readAsBytes();
    if (bytes.length > maxBytes) throw ReceiptImageTooLarge();
    final result = await api.postMultipart(
      ['receipts', 'parse'],
      requiresAuthentication: false,
      file: http.MultipartFile.fromBytes('file', bytes, filename: image.name),
      // Allow the backend's 30-second AI timeout plus upload/response time.
      requestTimeout: const Duration(seconds: 60),
    );
    if (result is! Map<String, dynamic> ||
        result['receipt'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid receipt response');
    }
    return ParsedReceipt(result['receipt'] as Map<String, dynamic>);
  }
}
