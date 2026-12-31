// KO: 온보딩 단계의 전진·복귀와 로그인 또는 설정 완료 후 홈으로 이동할 때 쓰는 페이지 전환을 정의한다. | EN: Defines page transitions for forward and back steps in onboarding and for entry to Home after login or setup.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 로그인 또는 설정이 완료되어 홈으로 이동할 때 전환을 적용한다.
class OnboardingHomeTransition {
  const OnboardingHomeTransition(this.access);
  final Object access;
}

const onboardingFadeDuration = Duration(milliseconds: 350);
const onboardingFadeCurve = Curves.easeInOut;

/// 온보딩 화면을 앞으로 이동할 때만 페이드 전환한다.
CustomTransitionPage<void> onboardingFadePage(BuildContext context, GoRouterState state, Widget child) => CustomTransitionPage<void>(
  key: state.pageKey,
  transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : onboardingFadeDuration,
  reverseTransitionDuration: Duration.zero,
  child: child,
  transitionsBuilder: (context, animation, secondaryAnimation, child) => FadeTransition(opacity: CurvedAnimation(parent: animation, curve: onboardingFadeCurve), child: child),
);
