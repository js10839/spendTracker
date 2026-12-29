import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_models.dart';
import '../models/manual_transaction.dart';
import 'widgets/receipt_editor.dart';

/// 수동 입력 진입 화면. 공통 폼의 저장과 화면 이동만 연결한다.
class ManualEntryPage extends StatelessWidget {
  const ManualEntryPage({
    super.key,
    required this.date,
    this.methods = const [],
    this.categories,
    required this.onSave,
  });

  final DateTime date;

  final List<CalendarPaymentMethod> methods;
  final Map<String, String>? categories;
  final Future<void> Function(ManualTransaction) onSave;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: ReceiptEditor(
      key: const Key('manual-entry-page'),
      title: 'Enter manually',
      date: date,
      methods: methods,
      categories: categories ?? const {},
      onSave: onSave,
      onCancel: () => Navigator.of(context).pop(),
      onSaved: (transaction) => Navigator.of(context).pop(transaction),
    ),
  );
}
