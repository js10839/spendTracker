// KO: 삭제할 지출의 정보를 확인시키고 삭제 요청 중·실패·완료 상태를 모달에 표시한다. | EN: Shows the expense being deleted and handles submission, failure, and completion in the confirmation dialog.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 거래 삭제를 확인하고, 저장 실패 시 같은 모달에서 다시 시도한다.
class ExpenseDeleteDialog extends StatefulWidget {
  const ExpenseDeleteDialog({
    super.key,
    required this.description,
    required this.onDelete,
  });

  final String description;
  final Future<void> Function() onDelete;

  @override
  State<ExpenseDeleteDialog> createState() => _ExpenseDeleteDialogState();
}

class _ExpenseDeleteDialogState extends State<ExpenseDeleteDialog> {
  bool _deleting = false;
  bool _failed = false;

  /// 삭제가 완료된 경우에만 호출 화면으로 성공 결과를 반환한다.
  Future<void> _delete() async {
    if (_deleting) return;
    setState(() {
      _deleting = true;
      _failed = false;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_deleting,
    child: Dialog(
      key: const Key('expense-delete-dialog'),
      backgroundColor: AppTokens.background,
      surfaceTintColor: AppTokens.background,
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      constraints: const BoxConstraints(maxWidth: 338),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          28,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.md,
          children: [
            const AppDestructiveWarningBadge(),
            Text(
              'Delete this expense?',
              textAlign: TextAlign.center,
              style: AppTypography.heading2,
            ),
            Text(
              widget.description,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(
                color: AppTokens.textBody,
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                'You can undo this right after deleting.',
                style: AppTypography.caption.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
            ),
            if (_failed)
              Semantics(
                liveRegion: true,
                child: Text(
                  'Unable to delete this expense. Please try again.',
                  textAlign: TextAlign.center,
                  style: AppTypography.caption.copyWith(
                    color: AppTokens.statusDanger,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Column(
                spacing: AppSpacing.sm,
                children: [
                  AppButton(
                    label: _deleting ? 'Deleting…' : 'Yes, delete',
                    variant: AppButtonVariant.danger,
                    onPressed: _deleting ? null : _delete,
                  ),
                  AppButton(
                    label: 'No, keep it',
                    variant: AppButtonVariant.surface,
                    onPressed: _deleting
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
