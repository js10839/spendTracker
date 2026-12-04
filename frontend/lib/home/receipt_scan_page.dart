import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api/api_client.dart';
import '../calendar/calendar_models.dart';
import '../data/receipts/receipt_repository.dart';
import '../data/transactions/manual_transaction.dart';
import '../design_system/tokens.dart';
import 'receipt_review_page.dart';

/// Select one gallery image, parse it, then review before saving.
class ReceiptScanPage extends StatefulWidget {
  const ReceiptScanPage({
    super.key,
    required this.repository,
    required this.date,
    required this.methods,
    required this.categories,
    required this.onSave,
    this.pickImage,
  });

  final ReceiptRepository repository;
  final DateTime date;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;
  final Future<XFile?> Function()? pickImage;

  @override
  State<ReceiptScanPage> createState() => _ReceiptScanPageState();
}

class _ReceiptScanPageState extends State<ReceiptScanPage> {
  ManualTransaction? _transaction;
  int? _total;
  String? _error;
  bool _picking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scan();
    });
  }

  Future<void> _scan() async {
    setState(() {
      _error = null;
      _picking = true;
    });
    try {
      final image =
          await (widget.pickImage?.call() ??
              ImagePicker().pickImage(
                source: ImageSource.gallery,
                requestFullMetadata: false,
              ));
      if (!mounted) return;
      if (image == null) {
        Navigator.of(context).pop();
        return;
      }
      setState(() => _picking = false);
      final result = await widget.repository.parse(image);
      if (!mounted) return;
      final transaction = result.toTransaction(
        fallbackDate: widget.date,
        categories: widget.categories,
      );
      final total = result.totalCents;
      setState(() {
        _transaction = transaction;
        _total = total;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error) {
          ReceiptImageTooLarge() => 'Choose an image smaller than 10 MiB.',
          PlatformException() => 'Unable to open your photos. Check photo access in Settings and try again.',
          ApiException(statusCode: 413) =>
            'Choose an image smaller than 10 MiB.',
          ApiException(statusCode: 422) => 'Unable to read this image. Choose a JPEG, PNG or WEBP receipt photo.',
          TimeoutException() || ApiException(statusCode: 504) =>
            'Receipt scanning timed out. Please try again.',
          _ => 'Unable to scan this receipt. Please try again.',
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final transaction = _transaction;
    if (transaction != null) {
      return ReceiptReviewPage(
        date: transaction.date,
        initialValue: transaction,
        receiptTotalCents: _total,
        methods: widget.methods,
        categories: widget.categories,
        onSave: widget.onSave,
      );
    }
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: AppBar(title: const Text('Scan a receipt')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error == null) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Text(
                  _picking
                      ? 'Choose a receipt photo'
                      : 'Scanning your receipt…',
                ),
              ] else ...[
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _scan,
                  child: const Text('Choose another photo'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
