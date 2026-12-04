import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'home/home_page.dart';
import 'dashboard/dashboard_page.dart';
import 'dashboard/dashboard_motion.dart';
import 'navigation/main_tab_shell.dart';
import 'profile/profile_page.dart';
import 'wallet/wallet_page.dart';
import 'auth/login_email_page.dart';
import 'auth/login_code_page.dart';
import 'auth/signup_page.dart';
import 'auth/auth_service.dart';
import 'auth/member_bootstrap.dart';
import 'onboarding/onboarding_page.dart';
import 'onboarding/onboarding_cards_page.dart';
import 'onboarding/onboarding_closing_page.dart';
// TODO: 수입 설정 화면을 다시 사용할 때 경로와 함께 복원한다.
// import 'onboarding/onboarding_income_page.dart';
import 'onboarding/onboarding_reminders_page.dart';
import 'onboarding/onboarding_ready_page.dart';
import 'onboarding/onboarding_setting_up_page.dart';
import 'onboarding/onboarding_summary.dart';
import 'onboarding/onboarding_setup_intro_page.dart';
import 'onboarding/onboarding_motion.dart';
import 'splash/splash_page.dart';
import 'navigation/swipe_back.dart';

final swipeBackRouteObserver = SwipeBackRouteObserver();
Object? _activeTabAccess;

/// 앱의 화면 경로를 한곳에서 관리한다.
// TODO: 공유 딥링크가 추가되면 인증 전 목적지를 보관하고 bootstrap 성공 후 유효한 경로로 복원한다.
final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
  observers: [swipeBackRouteObserver],
  // 탭 영역을 떠나면 이전 로그인 또는 게스트 진입 권한을 재사용하지 않는다.
  redirect: (_, state) {
    if (!{'/', '/dashboard', '/wallet', '/profile'}.contains(state.uri.path)) _activeTabAccess = null;
    return null;
  },
  routes: [
    GoRoute(
      path: '/splash',
      name: 'splash',
      // 페이드가 끝날 때까지 스플래시를 같은 위치에 유지한다.
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: splashFadeDuration,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            child,
        child: const SplashPage(),
      ),
    ),
    StatefulShellRoute.indexedStack(
      redirect: (_, state) {
        final supplied = _homeAccess(_dashboardAccess(state.extra));
        if (supplied is MemberHomeAccess || supplied is GuestHomeAccess) _activeTabAccess = supplied;
        final redirect = _homeRedirect(_activeTabAccess);
        if (redirect != null) _activeTabAccess = null;
        return redirect;
      },
      pageBuilder: (context, state, shell) {
        final child = MainTabShell(shell: shell);
        // 탭을 바꿀 때도 같은 Page 타입을 유지해 셸의 GlobalKey가 중복되지 않게 한다.
        return state.extra is OnboardingHomeTransition
            ? onboardingFadePage(context, state, child)
            : CustomTransitionPage<void>(
                key: state.pageKey,
                child: child,
                transitionDuration: Duration.zero,
                reverseTransitionDuration: Duration.zero,
                transitionsBuilder: (_, _, _, child) => child,
              );
      },
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/', name: 'home', builder: (_, state) => HomePage(isMember: _activeTabAccess is MemberHomeAccess))]),
        StatefulShellBranch(routes: [GoRoute(path: '/dashboard', name: 'dashboard', builder: (context, state) => DashboardPage(isMember: _activeTabAccess is MemberHomeAccess, onHome: () => MainTabScope.maybeOf(context)?.select(0), onWallet: () => MainTabScope.maybeOf(context)?.select(3), onProfile: () => MainTabScope.maybeOf(context)?.select(4)))]),
        StatefulShellBranch(routes: [GoRoute(path: '/wallet', name: 'wallet', builder: (_, state) => WalletPage(isMember: _activeTabAccess is MemberHomeAccess))]),
        StatefulShellBranch(routes: [GoRoute(path: '/profile', name: 'profile', builder: (_, state) => ProfilePage(isMember: _activeTabAccess is MemberHomeAccess))]),
      ],
    ),
    // TODO: 로그아웃 및 앱 사용 중 세션 무효화 시 온보딩으로 이동한다.
    GoRoute(
      path: '/signup',
      name: 'signup',
      redirect: (context, state) {
        final access = state.extra;
        return access is MemberHomeAccess &&
                access.onboardingRequired &&
                access.matchesSession(AuthService.instance)
            ? null
            : '/splash';
      },
      pageBuilder: (context, state) => onboardingFadePage(context, state, const SignupPage()),
    ),
    GoRoute(
      path: '/login',
      name: 'login-email',
      pageBuilder: (context, state) {
        const child = LoginEmailPage();
        if (state.extra != dashboardDetailOrigin) {
          return onboardingFadePage(context, state, child);
        }
        return MaterialPage<void>(key: state.pageKey, child: child);
      },
    ),
    GoRoute(
      path: '/login/code',
      name: 'login-code',
      pageBuilder: (context, state) => onboardingFadePage(context, state, LoginCodePage(
        email: state.extra is String ? state.extra as String : '',
      )),
    ),
    GoRoute(
      path: '/onboarding/setup/ready',
      name: 'onboarding-ready',
      pageBuilder: (context, state) => onboardingFadePage(context, state, const OnboardingReadyPage()),
    ),
    GoRoute(
      path: '/onboarding/setup/reminders',
      name: 'onboarding-reminders',
      pageBuilder: (context, state) => onboardingFadePage(context, state, OnboardingRemindersPage(
        summary: state.extra is OnboardingSummary
            ? state.extra as OnboardingSummary
            : const OnboardingSummary(),
      )),
    ),
    GoRoute(
      path: '/onboarding/setup/setting-up',
      name: 'onboarding-setting-up',
      pageBuilder: (context, state) => onboardingFadePage(context, state, OnboardingSettingUpPage(
        summary: state.extra is OnboardingSummary
            ? state.extra as OnboardingSummary
            : const OnboardingSummary(),
      )),
    ),
    // TODO: 수입 설정을 다시 포함할 때 연결한다.
    // GoRoute(path: '/onboarding/setup/income', name: 'onboarding-income',
    //   builder: (context, state) => OnboardingIncomePage(
    //     initialStep: state.extra is int ? state.extra as int : 3,
    //     cards: state.extra is Map<String, int> ? state.extra as Map<String, int> : const {},
    //   ),
    // ),
    GoRoute(
      path: '/onboarding/setup/closing',
      name: 'onboarding-closing',
      pageBuilder: (context, state) => onboardingFadePage(context, state, OnboardingClosingPage(
        cards: (state.extra as List<String>?) ?? const [],
      )),
    ),
    GoRoute(
      path: '/onboarding/setup/cards',
      name: 'onboarding-cards',
      pageBuilder: (context, state) => onboardingFadePage(context, state, const OnboardingCardsPage()),
    ),
    GoRoute(
      path: '/onboarding/setup',
      name: 'onboarding-setup',
      pageBuilder: (context, state) => onboardingFadePage(context, state, const OnboardingSetupIntroPage()),
    ),
    GoRoute(
      path: '/onboarding',
      name: 'onboarding',
      // 스플래시에서 이동할 때만 페이드를 적용한다.
      pageBuilder: (context, state) {
        if (state.extra != splashExitTransition) {
          return MaterialPage<void>(
            key: state.pageKey,
            child: const OnboardingPage(),
          );
        }
        return CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: splashFadeDuration,
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
          child: const OnboardingPage(),
        );
      },
    ),
  ],
);

String? _homeRedirect(Object? access) {
  final auth = AuthService.instance;
  if (access is MemberHomeAccess && access.matches(auth)) return null;
  if (access is GuestHomeAccess && auth.currentUserId == null) return null;
  return '/splash';
}

Object? _dashboardAccess(Object? entry) =>
    entry is ({Object? access, bool fromHome}) ? entry.access : entry;

Object? _homeAccess(Object? entry) =>
    entry is OnboardingHomeTransition ? entry.access : entry;
