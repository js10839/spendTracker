import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_models.dart';
import '../data/transactions/manual_transaction.dart';
import '../design_system/tokens.dart';
import 'home_preview_data.dart';
import 'widgets/receipt_editor.dart';

/// 수동 입력 진입 화면. 공통 폼의 저장과 화면 이동만 연결한다.
class ManualEntryPage extends StatelessWidget {
  const ManualEntryPage({
    super.key,
    required this.date,
    this.methods,
    this.categories,
    required this.onSave,
  });

  final DateTime date;

  /// null은 게스트 미리보기, 빈 목록은 실제 등록된 카드가 없는 상태
  final List<CalendarPaymentMethod>? methods;
  final Map<String, String>? categories;
  final Future<void> Function(ManualTransaction) onSave;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      key: const Key('manual-entry-page'),
      backgroundColor: AppTokens.background,
      body: ReceiptEditor(
        title: 'Enter manually',
        date: date,
        methods: methods ?? HomePreviewData.paymentMethods,
        showAddNewMethod: methods == null,
        categories: categories ?? const {},
        onSave: onSave,
        onCancel: () => Navigator.of(context).pop(),
        onSaved: (transaction) => Navigator.of(context).pop(transaction),
      ),
    ),
  );
}
