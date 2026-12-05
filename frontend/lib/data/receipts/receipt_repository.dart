import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../api/api_client.dart';
import '../../models/parsed_receipt.dart';

class ReceiptImageTooLarge implements Exception {}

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
