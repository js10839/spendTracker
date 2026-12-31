// KO: 온보딩 단계의 기본 버튼과 선택적 보조 링크를 공통 간격과 배치로 표시한다. | EN: Provides consistent placement and spacing for onboarding primary actions and optional secondary links.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 온보딩의 기본 버튼과 선택적인 하단 링크를 같은 간격으로 표시한다.
class OnboardingActions extends StatelessWidget {
  const OnboardingActions({
    super.key,
    required this.label,
    required this.onPressed,
    this.buttonKey,
    this.secondaryLabel,
    this.onSecondaryPressed,
    this.secondaryKey,
    this.labelStyle = AppButtonLabelStyle.regular,
    this.secondarySpacing = 14,
    this.disabledBackgroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;
  final Key? secondaryKey;
  final AppButtonLabelStyle labelStyle;
  final double secondarySpacing;
  final Color? disabledBackgroundColor;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppButton(
        key: buttonKey,
        label: label,
        labelStyle: labelStyle,
        onPressed: onPressed,
        variant: onPressed == null ? AppButtonVariant.disabled : AppButtonVariant.primary,
        disabledBackgroundColor: disabledBackgroundColor,
      ),
      if (secondaryLabel != null) ...[
        SizedBox(height: secondarySpacing),
        InkWell(
          key: secondaryKey,
          onTap: onSecondaryPressed,
          child: Text(
            secondaryLabel!,
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppTokens.textSecondary,
            ),
          ),
        ),
      ],
    ],
  );
}
