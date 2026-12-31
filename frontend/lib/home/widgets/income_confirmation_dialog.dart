// KO: 예정 급여 확인 모달에서 금액과 입금 정보를 보여주고 확정·다른 금액·보류 동작을 연결한다. | EN: Shows the planned paycheck amount and date and connects confirm, different-amount, and defer actions.

import 'package:flutter/material.dart';

import '../../models/income_models.dart';
import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../wallet/income_form_page.dart';
import '../home_format.dart';

/// 예정 수입을 실제 입금으로 확정한다.
class IncomeConfirmationDialog extends StatefulWidget {
  const IncomeConfirmationDialog({super.key, required this.plan, required this.onConfirm, this.onConfirmAmount});
  final IncomePlan plan;
  final Future<void> Function() onConfirm;
  final Future<void> Function(int)? onConfirmAmount;

  @override
  State<IncomeConfirmationDialog> createState() => _IncomeConfirmationDialogState();
}

class _IncomeConfirmationDialogState extends State<IncomeConfirmationDialog> {
  bool _saving = false;
  bool _failed = false;

  /// 금액을 센트 단위로 유지하면서 모달의 천 단위 구분자를 표시한다.
  String _amount(int cents) {
    final dollars = (cents ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '+\$$dollars.${(cents % 100).toString().padLeft(2, '0')}';
  }

  /// 서버 저장을 기다리고 실패하면 모달에서 다시 시도한다.
  Future<void> _confirm() async {
    if (_saving) return;
    setState(() { _saving = true; _failed = false; });
    try {
      await widget.onConfirm();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() { _saving = false; _failed = true; });
    }
  }

  /// 수입 입력 화면에서 달라진 실제 금액으로 이 회차를 확정한다.
  Future<void> _editAmount() async {
    final save = widget.onConfirmAmount!;
    final confirmed = await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(
      builder: (_) => IncomeFormPage(plan: widget.plan, onSave: (input) => save(input.amountCents)),
    ));
    if (mounted && confirmed == true) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.plan.displayDate;
    final today = DateUtils.isSameDay(date, DateTime.now());
    final when = today ? 'expected today, ' : 'expected ';
    final description = [if (widget.plan.fromName != null) widget.plan.fromName!, if (widget.plan.frequency != 'once') widget.plan.frequency, '$when${homeMonths[date.month - 1]} ${date.day}'].join(' · ');
    return AppMessageDialog(
      // TODO: 공용 입금 아이콘이 추가되면 이 빈 슬롯에 연결한다.
      icon: Container(width: 48, height: 48, decoration: BoxDecoration(color: AppTokens.brandLime, borderRadius: BorderRadius.circular(AppSpacing.lg))),
      title: 'Did your paycheck arrive?',
      value: _amount(widget.plan.amountCents),
      description: description,
      actions: [
        if (_failed) Text('Unable to confirm income. Please try again.', textAlign: TextAlign.center, style: AppTypography.bodyMedium.copyWith(color: AppTokens.statusDanger)),
        AppButton(label: 'Yes, add it', variant: AppButtonVariant.wallet, onPressed: _saving ? null : _confirm),
        AppButton(label: 'Different amount', variant: AppButtonVariant.dialogSurface, onPressed: _saving || widget.onConfirmAmount == null ? null : _editAmount),
        SizedBox(height: 44, child: TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: Text('Not yet', style: AppTypography.bodyMediumStrong.copyWith(color: AppPalette.neutral600)))),
      ],
    );
  }
}
