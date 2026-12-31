// KO: 기존 거래 값을 공용 영수증 편집기에 채우고, 수정 저장 결과를 호출한 홈 화면에 전달한다. | EN: Prefills the shared receipt editor with an existing expense and reports the save result to Home.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/calendar_models.dart';
import '../models/manual_transaction.dart';
import 'widgets/receipt_editor.dart';

/// 기존 거래의 저장을 공통 입력 폼에 연결한다.
class ExpenseEditPage extends StatelessWidget {
  const ExpenseEditPage({
    super.key,
    required this.initial,
    required this.methods,
    required this.categories,
    required this.onSave,
  });

  final ManualTransaction initial;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: ReceiptEditor(
      key: const Key('expense-edit-page'),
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
    ),
  );
}
