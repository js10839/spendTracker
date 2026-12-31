// KO: 게스트 프로필에서 회원가입 혜택을 안내하고 가입과 로그인 버튼을 표시한다. | EN: Shows signup benefits and account creation and sign-in actions in the guest profile.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 게스트가 회원가입과 로그인 화면으로 진입할 수 있게 안내한다.
class ProfileGuestCard extends StatelessWidget {
  const ProfileGuestCard({super.key, required this.onLogIn});

  final VoidCallback onLogIn;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.xl),
    decoration: BoxDecoration(
      color: AppTokens.brandLime,
      borderRadius: BorderRadius.circular(AppRadius.xl),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FREE TO JOIN',
          style: AppTypography.captionEyebrow.copyWith(
            color: AppTokens.textPrimary.withValues(alpha: .60),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Create your account', style: AppTypography.heading1),
        const SizedBox(height: AppSpacing.lg),
        for (final label in [
          'Back up your cards, calendar & receipts',
          'Pick up where you left off on any device',
          '15 free AI receipt scans every month',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 11,
                  backgroundColor: AppTokens.textPrimary,
                  child: AppIcon(
                    AppIconData.check,
                    size: 16,
                    color: AppTokens.background,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(label, style: AppTypography.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 6),
        AppButton(
          label: 'Create account',
          variant: AppButtonVariant.white,
          labelStyle: AppButtonLabelStyle.regular,
          onPressed: onLogIn,
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: InkWell(
            onTap: onLogIn,
            child: Text.rich(
              TextSpan(
                style: AppTypography.bodyMedium,
                children: [
                  TextSpan(
                    text: 'Already have an account? ',
                    style: TextStyle(
                      color: AppTokens.textPrimary.withValues(alpha: .6),
                    ),
                  ),
                  TextSpan(
                    text: 'Log in',
                    style: AppTypography.bodyMediumStrong,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
