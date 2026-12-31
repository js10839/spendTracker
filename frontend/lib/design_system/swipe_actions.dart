// KO: 행의 좌우 드래그·정착·닫기와 여러 행 중 열린 액션을 조율하는 공용 스와이프 UI다. | EN: Provides swipeable rows, settles or closes revealed actions, and coordinates which row is open within a group.

import 'package:flutter/material.dart';

import 'tokens.dart';

/// 같은 목록에서 스와이프한 행을 하나만 열어 둔다.
class AppSwipeActionsGroup extends StatefulWidget {
  const AppSwipeActionsGroup({super.key, required this.child});
  final Widget child;

  @override
  State<AppSwipeActionsGroup> createState() => _AppSwipeActionsGroupState();
}

class _AppSwipeActionsGroupState extends State<AppSwipeActionsGroup> {
  final ValueNotifier<Object?> _open = ValueNotifier(null);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SwipeActionsScope(open: _open, child: widget.child);
}

class _SwipeActionsScope extends InheritedNotifier<ValueNotifier<Object?>> {
  const _SwipeActionsScope({
    required ValueNotifier<Object?> open,
    required super.child,
  }) : super(notifier: open);

  /// 목록에서 공유하는 열린 행을 찾는다.
  static ValueNotifier<Object?> of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_SwipeActionsScope>()!
      .notifier!;
}

/// 좌우 스와이프로 행 뒤의 동작을 노출하며 수직 스크롤은 부모에 맡긴다.
class AppSwipeActions extends StatefulWidget {
  const AppSwipeActions({
    super.key,
    required this.itemId,
    this.child,
    this.childBuilder,
    required this.actions,
    this.revealExtent = 110,
    this.showHint = false,
    this.onHintFinished,
    this.actionsAlignment = Alignment.centerRight,
  }) : assert(child != null || childBuilder != null);
  final Object itemId;
  final Widget? child;
  final Widget Function(BuildContext context, double reveal)? childBuilder;
  final List<Widget> actions;
  final double revealExtent;
  final bool showHint;
  final VoidCallback? onHintFinished;
  final Alignment actionsAlignment;

  @override
  State<AppSwipeActions> createState() => _AppSwipeActionsState();
}

class _AppSwipeActionsState extends State<AppSwipeActions> with SingleTickerProviderStateMixin {
  double? _dragDistance;
  late final AnimationController _hint = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..addListener(() => setState(() {}))..addStatusListener((status) {
    if (status == AnimationStatus.completed) widget.onHintFinished?.call();
  });
  late final Animation<double> _hintOffset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -5.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -5.0, end: 5.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 5.0, end: -3.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -3.0, end: 3.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 3.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
  ]).animate(CurvedAnimation(parent: _hint, curve: const Interval(0, 1100 / 1300, curve: Curves.easeInOut)));
  bool _hintStarted = false;

  /// 표시 대상이 나타나면 한 번만 거래 행의 동작을 안내한다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startHint();
  }

  /// 부모가 안내를 취소하거나 새로 요청하면 애니메이션을 동기화한다.
  @override
  void didUpdateWidget(covariant AppSwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showHint && _hint.isAnimating) _hint.stop();
    if (widget.showHint && !oldWidget.showHint) _startHint();
  }

  /// 접근성 설정을 존중하고 첫 프레임 이후 안내를 시작한다.
  void _startHint() {
    if (!widget.showHint || _hintStarted) return;
    _hintStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.showHint) return;
      if (MediaQuery.disableAnimationsOf(context)) { widget.onHintFinished?.call(); return; }
      _hint.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _hint.dispose();
    super.dispose();
  }

  /// 손가락 이동을 열림 범위 안에서 추적한다.
  void _dragUpdate(DragUpdateDetails details, ValueNotifier<Object?> open) {
    setState(
      () => _dragDistance = ((_dragDistance ?? 0) - details.delta.dx).clamp(
        0,
        widget.revealExtent,
      ),
    );
    if (_dragDistance! > 0) open.value = widget.itemId;
  }

  /// 중간 지점을 넘긴 방향으로 행을 열거나 닫는다.
  void _dragEnd(ValueNotifier<Object?> open) {
    final shouldOpen = (_dragDistance ?? 0) >= widget.revealExtent / 2;
    open.value = shouldOpen ? widget.itemId : null;
    setState(() => _dragDistance = null);
  }

  @override
  Widget build(BuildContext context) {
    final open = _SwipeActionsScope.of(context);
    final isOpen = open.value == widget.itemId;
    final hintActive = widget.showHint && _hint.isAnimating;
    final distance = _dragDistance ?? (isOpen ? widget.revealExtent : 0.0);
    return TapRegion(
      onTapOutside: (_) {
        if (isOpen) open.value = null;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) =>
            _dragDistance = isOpen ? widget.revealExtent : 0,
        onHorizontalDragUpdate: (details) => _dragUpdate(details, open),
        onHorizontalDragEnd: (_) => _dragEnd(open),
        onHorizontalDragCancel: () => setState(() => _dragDistance = null),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: distance),
          duration: _dragDistance != null || MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          builder: (context, animatedDistance, child) => ClipRect(
          clipper: const _SwipeRowClipper(),
          child: Stack(
            alignment: Alignment.centerRight,
            children: [
              if (animatedDistance > 0 || distance > 0)
                Positioned.fill(
                  child: Align(alignment: widget.actionsAlignment, child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: widget.actions,
                  )),
                ),
              Transform.translate(
                offset: Offset(hintActive && animatedDistance == 0 ? _hintOffset.value : -animatedDistance, 0),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      // 스와이프할 때는 양쪽 구분선까지의 여백을 남긴다.
                      left: -AppSpacing.md,
                      top: animatedDistance > 0 ? 0 : -10,
                      right: 0,
                      bottom: animatedDistance > 0 ? 0 : -10,
                      child: Container(key: const Key('swipe-row-background'), decoration: BoxDecoration(
                        color: animatedDistance > 0 ? AppTokens.surface : hintActive
                            ? Color.lerp(AppTokens.surface, AppTokens.background, ((_hint.value - 1100 / 1300) / (200 / 1300)).clamp(0.0, 1.0))
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppSpacing.lg),
                      )),
                    ),
                    widget.childBuilder?.call(context, (animatedDistance / widget.revealExtent).clamp(0.0, 1.0)) ?? widget.child!,
                  ],
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

/// 행 높이를 바꾸지 않으면서 배경의 위아래 여백을 표시한다.
class _SwipeRowClipper extends CustomClipper<Rect> {
  const _SwipeRowClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-AppSpacing.md, -10, size.width, size.height + 10);

  @override
  bool shouldReclip(_SwipeRowClipper oldClipper) => false;
}
