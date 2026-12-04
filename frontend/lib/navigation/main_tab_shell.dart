import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../auth/auth_service.dart';

/// 유지된 탭에서 공통 셸의 직접 이동을 사용할 수 있게 한다.
class MainTabScope extends InheritedWidget {
  const MainTabScope({super.key, required this.shell, required super.child});
  final StatefulNavigationShell shell;

  /// 독립 화면에서는 기존 내비게이션 동작을 유지한다.
  static MainTabScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MainTabScope>();

  /// 하단 바의 인덱스를 셸 브랜치 인덱스로 변환한다.
  void select(int index) {
    final branch = switch (index) { 0 => 0, 1 => 1, 3 => 2, 4 => 3, _ => -1 };
    if (branch >= 0 && branch != shell.currentIndex) shell.goBranch(branch);
  }

  @override
  bool updateShouldNotify(MainTabScope oldWidget) => shell.currentIndex != oldWidget.shell.currentIndex;
}

/// 탭별 Navigator를 유지하고 Android 뒤로가기를 홈으로 연결한다.
class MainTabShell extends StatefulWidget {
  const MainTabShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  State<MainTabShell> createState() => _MainTabShellState();
}

class _MainTabShellState extends State<MainTabShell> {
  StreamSubscription<void>? _authSubscription;
  late final String? _initialUserId;

  @override
  void initState() {
    super.initState();
    final auth = AuthService.instance;
    _initialUserId = auth.currentUserId;
    if (auth is AuthStateObserver) {
      _authSubscription = (auth as AuthStateObserver).authChanges.listen((_) {
        if (!mounted || auth.currentUserId == _initialUserId) return;
        // 이전 계정의 유지된 탭을 폐기한 뒤 새 세션을 초기화한다.
        GoRouter.of(context).go(auth.currentUserId == null ? '/onboarding' : '/splash');
      });
    }
  }

  @override
  void dispose() { _authSubscription?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: widget.shell.currentIndex == 0,
    onPopInvokedWithResult: (didPop, _) { if (!didPop && widget.shell.currentIndex != 0) widget.shell.goBranch(0); },
    child: MainTabScope(shell: widget.shell, child: widget.shell),
  );
}

