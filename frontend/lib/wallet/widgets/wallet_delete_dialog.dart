// KO: 카드·수입 삭제 확인 모달을 열고 전달받은 삭제 요청의 진행·실패·성공 상태를 처리한다. | EN: Presents the shared card and income deletion dialog and handles progress, failure, and success for the supplied action.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 카드와 수입의 삭제를 같은 확인 화면에서 처리한다.
Future<bool?> showWalletDeleteDialog(
  BuildContext context, {
  required String title,
  required String summary,
  Color? cardColor,
  required String description,
  required String failureMessage,
  required Future<void> Function() onDelete,
}) => showDialog<bool>(
  context: context,
  builder: (_) => _WalletDeleteDialog(
    title: title,
    summary: summary,
    cardColor: cardColor,
    description: description,
    failureMessage: failureMessage,
    onDelete: onDelete,
  ),
);

class _WalletDeleteDialog extends StatefulWidget {
  const _WalletDeleteDialog({
    required this.title,
    required this.summary,
    required this.cardColor,
    required this.description,
    required this.failureMessage,
    required this.onDelete,
  });

  final String title, summary, description, failureMessage;
  final Color? cardColor;
  final Future<void> Function() onDelete;

  @override
  State<_WalletDeleteDialog> createState() => _WalletDeleteDialogState();
}

class _WalletDeleteDialogState extends State<_WalletDeleteDialog> {
  bool _deleting = false;
  bool _failed = false;

  /// 서버에서 성공하기 전에는 편집 화면으로 성공을 전달하지 않는다.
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
    child: AppMessageDialog.destructive(
      icon: const AppDestructiveWarningBadge(),
      title: widget.title,
      summary: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTokens.surface,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.sm,
            children: [
              if (widget.cardColor case final color?)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 10),
                ),
              Flexible(
                child: Text(
                  widget.summary,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyLargeStrong,
                ),
              ),
            ],
          ),
        ),
      ),
      description: widget.description,
      error: _failed ? widget.failureMessage : null,
      actions: [
        AppButton(
          label: _deleting ? 'Deleting…' : 'Yes, delete',
          variant: AppButtonVariant.danger,
          onPressed: _deleting ? null : _delete,
        ),
        AppButton(
          label: 'No, keep it',
          variant: AppButtonVariant.surface,
          onPressed: _deleting ? null : () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
}
