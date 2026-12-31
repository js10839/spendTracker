// KO: 고정 하단 버튼 근처에 스크롤 내용이 더 남아 있을 때만 그라데이션을 표시한다. | EN: Shows a bottom-edge gradient near fixed actions when more scroll content remains.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'tokens.dart';

/// 스크롤 영역 하단을 화면 배경으로 흐리게 표시하는 Stack용 오버레이다.
class AppScrollBottomFade extends StatelessWidget {
  const AppScrollBottomFade({super.key});

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    height: 28,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTokens.background.withValues(alpha: 0),
              AppTokens.background,
            ],
          ),
        ),
      ),
    ),
  );
}

/// 세로 스크롤에서 아래에 남은 콘텐츠가 있을 때만 하단 그라데이션을 그린다.
class AppScrollWithBottomFade extends StatefulWidget {
  const AppScrollWithBottomFade({super.key, required this.child});

  final Widget child;

  @override
  State<AppScrollWithBottomFade> createState() => _AppScrollWithBottomFadeState();
}

class _AppScrollWithBottomFadeState extends State<AppScrollWithBottomFade> {
  bool _hasMoreContent = false;
  bool? _pendingHasMoreContent;

  /// 내부 시트의 스크롤은 무시하고 폼 자체의 위치와 크기만 확인한다.
  bool _handleScroll(Notification notification) {
    final metrics = switch (notification) {
      ScrollNotification(depth: 0, :final metrics) => metrics,
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics == null || metrics.axis != Axis.vertical) return false;
    final hasMore = metrics.extentAfter > 0;
    if (_pendingHasMoreContent != null) {
      _pendingHasMoreContent = hasMore;
    } else if (hasMore != _hasMoreContent) {
      final scheduler = SchedulerBinding.instance;
      if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        // 뷰포트가 레이아웃 중 반동을 시작하면 프레임이 끝날 때 최신 값만 반영한다.
        _pendingHasMoreContent = hasMore;
        scheduler.addPostFrameCallback((_) {
          final pending = _pendingHasMoreContent!;
          _pendingHasMoreContent = null;
          if (mounted && pending != _hasMoreContent) {
            setState(() => _hasMoreContent = pending);
          }
        });
      } else {
        setState(() => _hasMoreContent = hasMore);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: _handleScroll,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_hasMoreContent) const AppScrollBottomFade(),
      ],
    ),
  );
}
