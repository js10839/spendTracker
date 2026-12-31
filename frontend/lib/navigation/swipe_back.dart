// KO: 오른쪽 스와이프 뒤로가기를 감지하며 최상단 라우트, 시스템 모달과 내부 제스처 우선순위를 확인한다. | EN: Recognizes right-swipe back gestures while respecting the top route, overlays, and child gestures.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 최상단 페이지를 추적해 대화상자와 바텀시트에서는 뒤로 스와이프를 막는다.
class SwipeBackRouteObserver extends NavigatorObserver {
  Route<dynamic>? current;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) { current = route; }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) { current = previousRoute; }
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) { if (current == oldRoute) current = newRoute; }
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) { if (current == route) current = previousRoute; }
}

/// 안쪽 가로 제스처와 세로 스크롤을 우선하며 명확한 오른쪽 스와이프만 처리한다.
class SwipeBack extends StatelessWidget {
  const SwipeBack({super.key, required this.child, this.onBack, this.canStart});
  final Widget child;
  final VoidCallback? onBack;
  final bool Function()? canStart;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    gestures: {
      _SwipeBackRecognizer: GestureRecognizerFactoryWithHandlers<_SwipeBackRecognizer>(
        () => _SwipeBackRecognizer(),
        (recognizer) { recognizer.onBack = onBack; recognizer.canStart = canStart; },
      ),
    },
    child: child,
  );
}

/// 터치 방향을 먼저 판별해 안쪽 가로 제스처가 제스처 경합을 먼저 처리하게 한다.
class _SwipeBackRecognizer extends OneSequenceGestureRecognizer {
  VoidCallback? onBack;
  bool Function()? canStart;
  int? _pointer;
  Offset _start = Offset.zero;
  Offset _delta = Offset.zero;
  bool _accepted = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (onBack == null || canStart?.call() == false || _pointer != null) return;
    _pointer = event.pointer;
    _start = event.position;
    _delta = Offset.zero;
    _accepted = false;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      _delta = event.position - _start;
      if (!_accepted && _delta.distance > kTouchSlop * 1.5) {
        if (_delta.dx > 0 && _delta.dx > _delta.dy.abs() * 1.5) {
          resolve(GestureDisposition.accepted);
        } else {
          resolve(GestureDisposition.rejected);
        }
      }
    } else if (event is PointerUpEvent) {
      if (_accepted && _delta.dx >= 64 && _delta.dx > _delta.dy.abs() * 1.5) onBack?.call();
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) { if (pointer == _pointer) _accepted = true; }

  @override
  void rejectGesture(int pointer) { if (pointer == _pointer) stopTrackingPointer(pointer); }

  @override
  void didStopTrackingLastPointer(int pointer) { _pointer = null; _accepted = false; }

  @override
  String get debugDescription => 'swipe back';
}
