// KO: 카드 캘린더 설정을 소개하고 사용자가 카드 선택을 시작하거나 나중으로 미루는 경로를 연결한다. | EN: Introduces card calendar setup and handles starting card selection or deferring setup.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_service.dart';
import '../auth/member_bootstrap.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import 'widgets/onboarding_actions.dart';
import 'widgets/onboarding_setup_illustration.dart';

/// 카드 캘린더 설정 전에 필요한 내용을 소개한다.
class OnboardingSetupIntroPage extends StatelessWidget {
  const OnboardingSetupIntroPage({super.key});

  /// 카드 선택 단계로 이동한다.
  void _startSetup(BuildContext context) => context.goNamed('onboarding-cards');

  /// 카드 설정을 건너뛰고 회원은 기존 완료 화면에서 초기화한다.
  void _skipSetup(BuildContext context) {
    if (AuthService.instance.currentUserId == null) {
      context.goNamed('home', extra: const GuestHomeAccess());
    } else {
      context.goNamed('onboarding-ready');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.twoXL,
                  AppSpacing.xl,
                  AppSpacing.lg,
                ),
                child: Column(
                  children: [
                    const OnboardingSetupIllustration(),
                    const SizedBox(height: AppSpacing.twoXL),
                    Text(
                      'Set up your card calendar\nin a minute',
                      textAlign: TextAlign.center,
                      style: AppTypography.heading1,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      "We'll mark your closing dates,\nso you see your bill coming before it lands.",
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyLarge.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: AppSpacing.twoXL),
                    OnboardingActions(
                      label: "Let's go",
                      onPressed: () => _startSetup(context),
                      buttonKey: const Key('onboarding-setup-continue'),
                      secondaryLabel: "I'll do it later",
                      onSecondaryPressed: () => _skipSetup(context),
                      secondaryKey: const Key('onboarding-setup-skip'),
                    ),
                    const SizedBox(height: AppSpacing.twoXL),
                    Text(
                      'By continuing, you agree to the Terms and Privacy Policy',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
