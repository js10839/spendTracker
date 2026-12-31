// KO: 메인 탭 상태를 유지하며 탭 선택, Android 뒤로가기, 인증이 바뀔 때의 진입 상태를 조율한다. | EN: Keeps main tabs mounted and coordinates tab selection, Android back handling, and access after auth changes.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../auth/auth_service.dart';
import '../design_system/tokens.dart';
import '../onboarding/onboarding_motion.dart';

/// 유지된 탭에서 공통 셸의 직접 이동을 사용할 수 있게 한다.
class MainTabScope extends InheritedWidget {
  const MainTabScope({super.key, required this.shell, required this.memberId, required super.child});
  final StatefulNavigationShell shell;
  final String? memberId;

  /// 독립 화면에서는 기존 내비게이션 동작을 유지한다.
  static MainTabScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MainTabScope>();

  /// 하단 바의 인덱스를 셸 브랜치 인덱스로 변환한다.
  void select(int index) {
    final branch = switch (index) { 0 => 0, 1 => 1, 3 => 2, 4 => 3, _ => -1 };
    if (branch >= 0 && branch != shell.currentIndex) shell.goBranch(branch);
  }

  @override
  bool updateShouldNotify(MainTabScope oldWidget) =>
      memberId != oldWidget.memberId || shell.currentIndex != oldWidget.shell.currentIndex;
}

/// 탭별 Navigator를 유지하고 Android 뒤로가기를 홈으로 연결한다.
class MainTabShell extends StatefulWidget {
  const MainTabShell({super.key, required this.shell, required this.memberId, this.fadeOnEntry = false});
  final StatefulNavigationShell shell;
  final String? memberId;
  final bool fadeOnEntry;

  @override
  State<MainTabShell> createState() => _MainTabShellState();
}

class _MainTabShellState extends State<MainTabShell> {
  StreamSubscription<void>? _authSubscription;
  late final String? _initialUserId;
  late final Object? _initialSessionIdentity;
  late final bool _fadeReusedRoute = widget.fadeOnEntry &&
      ModalRoute.of(context)?.animation?.isCompleted == true &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    final auth = AuthService.instance;
    _initialUserId = auth.currentUserId;
    _initialSessionIdentity = auth.currentSessionIdentity;
    if (auth is AuthStateObserver) {
      _authSubscription = (auth as AuthStateObserver).authChanges.listen((_) {
        final userId = auth.currentUserId;
        if (!mounted || (userId == _initialUserId && auth.currentSessionIdentity == _initialSessionIdentity)) return;
        final router = GoRouter.of(context);
        // 게스트 탭 위의 OTP 화면이 초기화와 로그인 완료 이동을 담당한다.
        if (_initialUserId == null && router.state.name == 'login-code') return;
        // 이전 계정의 유지된 탭을 폐기한 뒤 새 세션을 초기화한다.
        router.go(userId == null ? '/onboarding' : '/splash');
      });
    }
  }

  @override
  void dispose() { _authSubscription?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final child = PopScope(
      canPop: widget.shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && widget.shell.currentIndex != 0) widget.shell.goBranch(0); },
      child: MainTabScope(shell: widget.shell, memberId: widget.memberId, child: widget.shell),
    );
    // 기존 셸 라우트가 재사용되면 라우트 애니메이션 대신 회원 탭 내용을 페이드한다.
    if (!_fadeReusedRoute) return child;
    return ColoredBox(
      color: AppTokens.background,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: onboardingFadeDuration,
        curve: onboardingFadeCurve,
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: child,
      ),
    );
  }
}

