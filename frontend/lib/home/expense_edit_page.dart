import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_models.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/manual_transaction.dart';
import 'widgets/receipt_editor.dart';

/// 기존 거래의 저장과 삭제를 공통 입력 폼에 연결한다.
class ExpenseEditPage extends StatelessWidget {
  const ExpenseEditPage({
    super.key,
    required this.initial,
    required this.methods,
    required this.categories,
    required this.onSave,
    required this.onDelete,
  });

  final ManualTransaction initial;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;
  final Future<bool> Function() onDelete;

  /// 삭제를 취소하거나 재시도가 필요하면 입력 화면을 유지한다.
  Future<void> _delete(BuildContext context) async {
    FocusScope.of(context).unfocus();
    if (await onDelete() && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      key: const Key('expense-edit-page'),
      backgroundColor: AppTokens.background,
      body: ReceiptEditor(
        title: 'Edit expense',
        saveLabel: 'Save changes',
        date: initial.date,
        initialValue: initial,
        methods: methods,
        categories: categories,
        onCancel: () => Navigator.of(context).pop(),
        onSave: onSave,
        onSaved: (transaction) => Navigator.of(context).pop(transaction),
        isExpenseEdit: true,
        footer: SizedBox(
          height: 56,
          child: TextButton(
            onPressed: () => _delete(context),
            style: TextButton.styleFrom(
              backgroundColor: Color.alphaBlend(
                AppTokens.statusDanger.withValues(alpha: .11),
                AppTokens.background,
              ),
              foregroundColor: AppTokens.statusDanger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: AppTypography.labelButton,
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                AppTrashIcon(color: AppTokens.statusDanger),
                Text('Delete expense'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
