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
import '../data/users/receipt_quota_state.dart';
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
  final ReceiptQuotaState? quota;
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
  bool _monthlyLimitReached = false;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    final quota = widget.quota;
    if (quota == null) return;
    unawaited(quota.refresh());
    _lifecycle = AppLifecycleListener(onResume: () {
      if (ModalRoute.of(context)?.isCurrent == true) unawaited(quota.refresh());
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  /// 카메라와 갤러리의 이미지를 동일한 파싱 요청으로 처리한다.
  Future<void> _parseImage(XFile image) async {
    if (_parsing) return;
    final quota = widget.quota;
    if (quota != null && !quota.isCurrent) return;
    setState(() {
      _error = null;
      _monthlyLimitReached = false;
      _parsing = true;
    });
    try {
      final result = await widget.repository.parse(image);
      // 서버는 검토 화면에서 거래를 저장하기 전에 스캔 성공을 기록한다.
      unawaited(quota?.refresh(force: true));
      if (!mounted || quota?.isCurrent == false) return;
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
      // Nginx의 IP 제한도 429를 쓰므로 월간 사용량 오류는 응답 상세로 판별한다.
      final monthlyLimitReached = error is ApiException &&
          error.statusCode == 429 &&
          error.detail == 'Monthly receipt scan limit reached';
      if (monthlyLimitReached) unawaited(quota?.refresh(force: true));
      if (!mounted || quota?.isCurrent == false) return;
      _monthlyLimitReached = monthlyLimitReached;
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
    final state = widget.quota;
    if (state == null) return _buildScan(null);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => _buildScan(state.quota?.remaining),
    );
  }

  /// 카메라와 월간 한도 안내에 같은 서버 잔여량을 표시한다.
  Widget _buildScan(int? remaining) {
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
      return ReceiptCaptureView(
        remaining: remaining,
        pickImage: widget.pickImage,
        createCamera: widget.createCamera,
        onImage: _parseImage,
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
                if (_monthlyLimitReached && remaining != null)
                  Text('$remaining scans left'),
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
