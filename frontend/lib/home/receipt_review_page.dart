import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_models.dart';
import '../models/manual_transaction.dart';
import '../design_system/tokens.dart';
import 'widgets/receipt_editor.dart';

/// 촬영·인식된 영수증을 공통 입력 폼에서 검토한다.
class ReceiptReviewPage extends StatelessWidget {
  const ReceiptReviewPage({
    super.key,
    required this.date,
    required this.initialValue,
    this.receiptTotalCents,
    required this.methods,
    required this.categories,
    required this.onSave,
  });

  final DateTime date;
  final ManualTransaction initialValue;
  final int? receiptTotalCents;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        key: const Key('receipt-review-page'),
        backgroundColor: AppTokens.background,
        body: ReceiptEditor(
          keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
          title: 'Edit receipt',
          date: date,
          initialValue: initialValue,
          isReceiptReview: true,
          receiptTotalCents: receiptTotalCents,
          methods: methods,
          categories: categories,
          onCancel: () => Navigator.of(context).pop(),
          onSave: onSave,
          onSaved: (transaction) => Navigator.of(context).pop(transaction),
        ),
      ),
    );
  }
}
