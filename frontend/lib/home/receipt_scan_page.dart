// KO: 카메라나 갤러리에서 받은 영수증을 파싱하고 로딩·실패 상태와 검토 화면 전환을 관리한다. | EN: Parses receipts captured by camera or selected from the gallery and coordinates loading, retry, and review.

import 'dart:async';

import 'package:camera/camera.dart' show CameraController;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api/api_client.dart';
import '../models/calendar_models.dart';
import '../data/receipts/receipt_repository.dart';
import '../design_system/tokens.dart';
import '../models/manual_transaction.dart';
import '../models/user_models.dart';
import 'receipt_review_page.dart';
import 'widgets/receipt_capture_view.dart';
import 'widgets/receipt_loading_view.dart';

/// 촬영하거나 선택한 사진을 파싱해 저장 전 검토 화면으로 연결한다.
class ReceiptScanPage extends StatefulWidget {
  const ReceiptScanPage({
    super.key,
    required this.repository,
    required this.date,
    required this.methods,
    required this.categories,
    required this.onSave,
    this.quota,
    this.pickImage,
    this.createCamera,
  });

  final ReceiptRepository repository;
  final DateTime date;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;
  final Future<ReceiptQuota?>? quota;
  final Future<XFile?> Function()? pickImage;
  final Future<CameraController> Function()? createCamera;

  @override
  State<ReceiptScanPage> createState() => _ReceiptScanPageState();
}

class _ReceiptScanPageState extends State<ReceiptScanPage> {
  ManualTransaction? _transaction;
  int? _total;
  String? _error;
  bool _parsing = false;

  /// 카메라와 갤러리의 이미지를 동일한 파싱 요청으로 처리한다.
  Future<void> _parseImage(XFile image) async {
    if (_parsing) return;
    setState(() {
      _error = null;
      _parsing = true;
    });
    try {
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
          ApiException(statusCode: 502) =>
            'We couldn’t read this receipt. Retake the photo or add items yourself.',
          ApiException(detail: final String detail) when detail.trim().isNotEmpty =>
            detail.trim(),
          ApiException(statusCode: 413) =>
            'Choose an image smaller than 10 MiB.',
          ApiException(statusCode: 422) =>
            'Unable to read this image. Choose a JPEG, PNG or WEBP receipt photo.',
          TimeoutException() || ApiException(statusCode: 504) =>
            'Receipt scanning timed out. Please try again.',
          _ => 'Unable to scan this receipt. Please try again.',
        },
      );
    } finally {
      if (mounted) setState(() => _parsing = false);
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
    if (!_parsing && _error == null) {
      return FutureBuilder<ReceiptQuota?>(
        future: widget.quota,
        builder: (context, snapshot) => ReceiptCaptureView(
          remaining: snapshot.data?.remaining,
          pickImage: widget.pickImage,
          createCamera: widget.createCamera,
          onImage: _parseImage,
        ),
      );
    }
    if (_parsing) return const ReceiptLoadingView();
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: AppBar(
        title: const Text('Scan a receipt'),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() => _error = null),
                  child: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
