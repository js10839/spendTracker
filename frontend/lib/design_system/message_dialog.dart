// KO: 안내·확인·삭제 모달에서 쓰는 제목, 본문, 상태 메시지와 액션 배치를 제공한다. | EN: Provides the shared title, content, status, and action layout for informational, confirmation, and destructive dialogs.

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

/// 아이콘과 메시지, 여러 동작을 조합해 표시하는 공통 대화상자다.
class AppMessageDialog extends StatelessWidget {
  const AppMessageDialog({super.key, this.icon, required this.title, required this.description, required this.actions, this.value, this.horizontalActions = false})
    : _destructive = false, summary = null, error = null;

  /// 위험 동작은 대상 요약과 세로 버튼을 함께 표시한다.
  const AppMessageDialog.destructive({
    super.key,
    required this.icon,
    required this.title,
    required this.summary,
    required this.description,
    required this.actions,
    this.error,
  }) : _destructive = true, value = null, horizontalActions = false;

  final bool _destructive;
  final Widget? icon;
  final Widget? summary;
  final String? error;
  final bool horizontalActions;
  final String title;
  final String? value;
  final String description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppTokens.background,
    insetPadding: EdgeInsets.symmetric(horizontal: _destructive ? AppSpacing.xl : AppSpacing.fourXL, vertical: AppSpacing.twoXL),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_destructive ? AppRadius.xl : AppRadius.lg)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: _destructive ? 338 : horizontalActions ? 340 : 322),
      child: SingleChildScrollView(
        child: Padding(
          padding: _destructive
              ? const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.twoXL, AppSpacing.xl, AppSpacing.xl)
              : horizontalActions ? const EdgeInsets.fromLTRB(24, 24, 24, 20) : const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.twoXL, AppSpacing.xl, AppSpacing.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (icon != null) ...[Center(child: icon), SizedBox(height: _destructive ? AppSpacing.md : AppSpacing.sm)],
            Text(title, textAlign: TextAlign.center, style: _destructive ? AppTypography.heading2 : AppTypography.heading3),
            if (summary != null) ...[
              const SizedBox(height: AppSpacing.md),
              Center(child: summary),
            ],
            if (value != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(value!, textAlign: TextAlign.center, style: AppTypography.displayLarge),
            ],
            SizedBox(height: _destructive ? AppSpacing.md : AppSpacing.sm),
            Text(description, textAlign: TextAlign.center, style: AppTypography.bodyMedium.copyWith(color: _destructive ? AppTokens.textBody : AppPalette.neutral600)),
            if (error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(error!, textAlign: TextAlign.center, style: AppTypography.caption.copyWith(color: AppTokens.statusDanger)),
              ),
            ],
            if (actions.isNotEmpty) ...[
              SizedBox(height: _destructive ? AppSpacing.xl : AppSpacing.lg),
              if (horizontalActions) Row(children: [for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: actions[i])]]) else for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                actions[i],
              ],
            ],
          ]),
        ),
      ),
    ),
  );
}
