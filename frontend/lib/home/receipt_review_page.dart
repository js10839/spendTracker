import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_models.dart';
import '../data/transactions/manual_transaction.dart';
import '../design_system/tokens.dart';
import 'home_preview_data.dart';
import 'widgets/category_sheet.dart';
import 'widgets/receipt_editor.dart';

/// 촬영·인식된 영수증을 검토한다. 인식 결과가 없으면 Figma 예시를 표시한다.
/// 예시 데이터는 서버에 저장하지 않는다.
class ReceiptReviewPage extends StatelessWidget {
  const ReceiptReviewPage({
    super.key,
    required this.date,
    this.initialValue,
    this.receiptTotalCents,
    this.methods,
    this.categories,
    this.onSave,
  }) : assert(initialValue == null || receiptTotalCents != null),
       assert(initialValue == null || onSave != null);

  final DateTime date;
  final ManualTransaction? initialValue;
  final int? receiptTotalCents;
  final List<CalendarPaymentMethod>? methods;
  final Map<String, String>? categories;
  final Future<void> Function(ManualTransaction)? onSave;

  // initialValue가 없으면 예시 데이터 출력
  @override
  Widget build(BuildContext context) {
    final isPreview = initialValue == null;
    final availableMethods = isPreview
        ? HomePreviewData.paymentMethods
        : methods ?? const <CalendarPaymentMethod>[];
    final availableCategories = isPreview
        ? {
            for (final category in ItemCategory.values)
              category.name: category == ItemCategory.grocery
                  ? 'Food'
                  : category.label,
          }
        : categories ?? const <String, String>{};
    final initial =
        initialValue ??
        ManualTransaction(
          date: DateTime(2026, 8, 24),
          paymentMethodId: availableMethods.first.id,
          merchant: 'Trader Joe’s',
          items: const [
            ManualTransactionItem(
              name: 'Chicken thighs',
              categoryId: 'grocery',
              amountCents: 899,
            ),
            ManualTransactionItem(
              name: 'Dish soap',
              categoryId: 'living',
              amountCents: 329,
            ),
            ManualTransactionItem(
              name: 'Flower bouquet',
              categoryId: 'etc',
              amountCents: 599,
            ),
          ],
          taxCents: 146,
          tipCents: 0,
          memo: '',
        );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        key: const Key('receipt-review-page'),
        backgroundColor: AppTokens.background,
        body: ReceiptEditor(
          title: 'Edit receipt',
          date: date,
          initialValue: initial,
          receiptTotalCents: receiptTotalCents ?? 1973,
          methods: availableMethods,
          categories: availableCategories,
          onCancel: () => Navigator.of(context).pop(),
          onSave: isPreview ? (_) async {} : onSave!,
          onSaved: (transaction) {
            if (isPreview) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'This is a sample receipt. Capture a receipt before saving.',
                  ),
                ),
              );
            } else {
              Navigator.of(context).pop(transaction);
            }
          },
        ),
      ),
    );
  }
}
