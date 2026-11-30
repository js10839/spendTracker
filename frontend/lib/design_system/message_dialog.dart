import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

/// 아이콘과 메시지, 여러 동작을 조합해 표시하는 공통 대화상자다.
class AppMessageDialog extends StatelessWidget {
  const AppMessageDialog({super.key, this.icon, required this.title, required this.description, required this.actions, this.value, this.horizontalActions = false});

  final Widget? icon;
  final bool horizontalActions;
  final String title;
  final String? value;
  final String description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppTokens.background,
    insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.fourXL, vertical: AppSpacing.twoXL),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: horizontalActions ? 340 : 322),
      child: SingleChildScrollView(
        child: Padding(
          padding: horizontalActions ? const EdgeInsets.fromLTRB(24, 24, 24, 20) : const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.twoXL, AppSpacing.xl, AppSpacing.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (icon != null) ...[Center(child: icon), const SizedBox(height: AppSpacing.sm)],
            Text(title, textAlign: TextAlign.center, style: AppTypography.heading3),
            if (value != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(value!, textAlign: TextAlign.center, style: AppTypography.displayLarge),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(description, textAlign: TextAlign.center, style: AppTypography.bodyMedium.copyWith(color: AppPalette.neutral600)),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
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
