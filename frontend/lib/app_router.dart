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

/// 승인된 회원 탭이 이미 있으면 알림에서 홈으로 바로 이동한다.
bool openHomeFromCardReminder() {
  final access = _activeTabAccess;
  if (access is! MemberHomeAccess || !access.matches(AuthService.instance)) return false;
  // 셸이 유지되므로 루트에서 열린 시트나 입력 화면은 별도로 닫는다.
  appRouter.routerDelegate.navigatorKey.currentState?.popUntil((route) => route.settings is Page);
  appRouter.goNamed('home', extra: access);
  return true;
}

/// 앱의 화면 경로를 한곳에서 관리한다.
// TODO: 공유 딥링크가 추가되면 인증 전 목적지를 보관하고 bootstrap 성공 후 유효한 경로로 복원한다.
final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
  observers: [swipeBackRouteObserver],
  // 이메일·OTP 화면을 위에 열어도 현재 탭의 권한은 인증 상태가 바뀔 때까지 유지한다.
  redirect: (_, _) {
    final access = _activeTabAccess;
    final auth = AuthService.instance;
    if ((access is GuestHomeAccess && auth.currentUserId != null) ||
        (access is MemberHomeAccess && !access.belongsToSession(auth))) {
      _activeTabAccess = null;
    }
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
        final fadeOnEntry = state.extra is OnboardingHomeTransition;
        // 게스트 탭에서 로그인하면 셸의 인증 구독과 화면 상태를 회원 기준으로 교체한다.
        final memberId = switch (_activeTabAccess) {
          MemberHomeAccess(:final userId) => userId,
          _ => null,
        };
        final child = MainTabShell(key: ValueKey(memberId), shell: shell, memberId: memberId, fadeOnEntry: fadeOnEntry);
        // 탭을 바꿀 때도 같은 Page 타입을 유지해 셸의 GlobalKey가 중복되지 않게 한다.
        return fadeOnEntry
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
        StatefulShellBranch(routes: [GoRoute(path: '/', name: 'home', builder: (context, state) {
          final memberId = MainTabScope.maybeOf(context)?.memberId;
          return HomePage(key: ValueKey(memberId), isMember: memberId != null);
        })]),
        StatefulShellBranch(routes: [GoRoute(path: '/dashboard', name: 'dashboard', builder: (context, state) {
          final memberId = MainTabScope.maybeOf(context)?.memberId;
          return DashboardPage(key: ValueKey(memberId), isMember: memberId != null, onHome: () => MainTabScope.maybeOf(context)?.select(0), onWallet: () => MainTabScope.maybeOf(context)?.select(3), onProfile: () => MainTabScope.maybeOf(context)?.select(4));
        })]),
        StatefulShellBranch(routes: [GoRoute(path: '/wallet', name: 'wallet', builder: (context, state) {
          final memberId = MainTabScope.maybeOf(context)?.memberId;
          return WalletPage(key: ValueKey(memberId), isMember: memberId != null);
        })]),
        StatefulShellBranch(routes: [GoRoute(path: '/profile', name: 'profile', builder: (context, state) {
          final memberId = MainTabScope.maybeOf(context)?.memberId;
          return ProfilePage(key: ValueKey(memberId), isMember: memberId != null);
        })]),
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
