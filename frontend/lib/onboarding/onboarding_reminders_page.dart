// KO: 카드 마감 알림의 예시를 보여주고, 사용자가 허용하거나 건너뛴 뒤 설정 저장으로 진행한다. | EN: Previews card closing reminders, handles opt-in or skip, and advances to the setup save step.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import 'onboarding_summary.dart';
import 'widgets/onboarding_actions.dart';
import 'widgets/onboarding_animation.dart';
import '../notifications/card_reminders.dart';

/// 카드 마감 알림의 예시와 권한 선택을 보여준다.
class OnboardingRemindersPage extends StatelessWidget {
  const OnboardingRemindersPage({super.key, required this.summary});
  final OnboardingSummary summary;

  /// 알림 권한 설정이 추가되면 권한 요청 결과를 처리한다.
  Future<void> _enableReminders(BuildContext context) async {
    try { await CardReminders.instance.enable(); } catch (_) { /* 권한 요청이 실패해도 온보딩을 진행한다. */ }
    if (context.mounted) _continue(context);
  }

  /// 알림을 건너뛴 선택을 저장하고 온보딩을 계속한다.
  Future<void> _skipReminders(BuildContext context) async {
    try { await CardReminders.instance.disable(); } catch (_) { /* 설정 실패가 온보딩을 막지 않게 한다. */ }
    if (context.mounted) _continue(context);
  }

  /// 설정 화면으로 이동한다.
  void _continue(BuildContext context) =>
      context.goNamed('onboarding-setting-up', extra: summary);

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
                  AppSpacing.fourXL,
                  AppSpacing.xl,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Get a heads-up before your cards close',
                      textAlign: TextAlign.center,
                      style: AppTypography.heading1,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'One reminder 3 days before each closing date. Nothing else.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyLarge.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.twoXL),
                    const OnboardingAnimation(
                      asset: 'assets/onboarding/reminder.gif',
                      width: 370,
                      height: 280,
                    ),
                    const Spacer(),
                    const SizedBox(height: AppSpacing.twoXL),
                    OnboardingActions(
                      label: 'Turn on reminders',
                      onPressed: () => _enableReminders(context),
                      secondaryLabel: 'Not now',
                      onSecondaryPressed: () => _skipReminders(context),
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
