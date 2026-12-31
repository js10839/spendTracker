// KO: 가입 전 소개 화면의 단계, 건너뛰기와 뒤로가기를 처리하고 로그인이나 카드 설정 소개로 연결한다. | EN: Manages pre-signup introduction steps, skip, and back navigation and links to sign-in or the card setup intro.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import 'widgets/onboarding_actions.dart';
import 'widgets/onboarding_illustrations.dart';
import '../navigation/swipe_back.dart';

/// 로그인 또는 회원가입 전에 앱 사용법을 소개한다.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _page = 0;
  bool _backward = false;
  int _transitionVersion = 0;

  /// 튜토리얼 페이지를 전환한다.
  void _showPage(int page) {
    setState(() { _backward = page < _page; if (_backward) _transitionVersion++; _page = page; });
  }

  /// 온보딩 소개를 마치고 카드 캘린더 설정 안내로 이동한다.
  void _openSetupIntro() {
    context.goNamed('onboarding-setup');
  }

  /// 기존 회원의 이메일 인증을 시작한다.
  void _openLogin() => context.pushNamed('login-email');

  @override
  /// 안전 영역에 맞춰 온보딩의 공통 레이아웃을 표시한다.
  Widget build(BuildContext context) => SwipeBack(
    onBack: _page > 0 ? () => _showPage(_page - 1) : null,
    child: Scaffold(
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
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Column(children: [AnimatedSwitcher(
                  key: ValueKey(_transitionVersion),
                  duration: _backward || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
                  reverseDuration: _backward || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
                  switchInCurve: Curves.easeInOut,
                  switchOutCurve: Curves.easeInOut,
                  child: KeyedSubtree(key: ValueKey(_page), child: _page == 0 ? _welcome() : _tutorial()),
                ), const Spacer(), const SizedBox(height: AppSpacing.lg), OnboardingActions(
                  buttonKey: ValueKey('onboarding-continue-$_page'),
                  label: 'Continue',
                  labelStyle: AppButtonLabelStyle.standard,
                  secondarySpacing: AppSpacing.lg,
                  onPressed: _page == 3 ? _openLogin : () => _showPage(_page + 1),
                  secondaryKey: const Key('onboarding-skip'),
                  onSecondaryPressed: _page == 3 ? _openSetupIntro : () => _showPage(3),
                  secondaryLabel: _page == 0 ? null : _page == 3 ? 'Continue without login' : 'Skip',
                ), if (_page == 0) ...[const SizedBox(height: AppSpacing.lg), const SizedBox(height: 21)]]),
              ),
            ),
          ),
        ),
      ),
    ),
  ));

  /// GIF와 소개 문구가 있는 첫 화면을 표시한다.
  Widget _welcome() => Column(
    children: [
      const SizedBox(height: 36),
      const SizedBox(height: AppSpacing.lg),
      const SizedBox(height: AppSpacing.twoXL),
      Text(
        'Know your card bill',
        textAlign: TextAlign.center,
        style: AppTypography.displayNumber,
      ),
      Text(
        'before it closes',
        textAlign: TextAlign.center,
        style: AppTypography.displayNumber,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'SPENDING, BY STATEMENT CYCLE',
        textAlign: TextAlign.center,
        style: AppTypography.caption.copyWith(color: AppTokens.textAccent),
      ),
      const SizedBox(height: AppSpacing.lg),
      const OnboardingWelcomeIllustration(),
      const SizedBox(height: AppSpacing.lg),
      Text(
          "See each card's bill before it closes.\nSnap receipts to log every item.",
          textAlign: TextAlign.center,
          style: AppTypography.bodyLargeStrong.copyWith(color: AppTokens.textBody),
        ),
    ],
  );

  /// 세 단계에 공통인 진행 표시와 설명, 버튼을 배치한다.
  Widget _tutorial() {
    final title = [
      'Your card, your cycle',
      'Snap, and it’s sorted',
      'Add your first card',
    ][_page - 1];
    final eyebrow = [
      'NO CARD NUMBER NEEDED',
      'AI SPLITS EVERY RECEIPT',
      'JUST A NAME AND A CLOSING DATE',
    ][_page - 1];
    final description = [
      "Billing cycles don't follow the calendar.\nTell us the closing date, we'll track the rest.",
      'Snap a receipt, we sort every item.\nYou just review and save.',
      'No card numbers, no bank logins.\nJust a name and a closing date.',
    ][_page - 1];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Row(
            children: [
              AppBackButton(onPressed: () => _showPage(_page - 1)),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$_page / 3',
                      style: AppTypography.caption.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppProgress(step: _page),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              const SizedBox(width: 36),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.fourXL),
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppTypography.displayNumber,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          eyebrow,
          textAlign: TextAlign.center,
          style: AppTypography.caption.copyWith(color: AppTokens.textAccent),
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(height: 348, child: Center(child: OnboardingIllustration(page: _page))),
        const SizedBox(height: AppSpacing.lg),
        Text(
          description,
          textAlign: TextAlign.center,
          style: AppTypography.bodyLargeStrong.copyWith(color: AppTokens.textBody),
        ),
      ],
    );
  }
}
