// KO: OTP 검증 중 코드 칸 위로 움직이는 스캔 라인과 그라데이션을 그린다. | EN: Renders the moving scan line and gradient across OTP cells during verification.

import 'package:flutter/material.dart';

import 'tokens.dart';

/// 인증번호 위에 실제 검증 중에만 반복되는 스캔 효과를 표시한다.
class AppCodeVerificationScan extends StatefulWidget {
  const AppCodeVerificationScan({super.key, required this.verifying, required this.child});
  final bool verifying;
  final Widget child;

  @override
  State<AppCodeVerificationScan> createState() => _AppCodeVerificationScanState();
}

class _AppCodeVerificationScanState extends State<AppCodeVerificationScan> with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));

  /// 검증 중에만 스캔을 반복하고 접근성 설정에 따라 움직임을 생략한다.
  void _syncAnimation() {
    if (widget.verifying && !MediaQuery.disableAnimationsOf(context)) {
      if (!_scan.isAnimating) _scan.repeat(reverse: true);
    } else {
      _scan.stop();
    }
  }

  @override
  void didChangeDependencies() { super.didChangeDependencies(); _syncAnimation(); }

  @override
  void didUpdateWidget(covariant AppCodeVerificationScan oldWidget) { super.didUpdateWidget(oldWidget); _syncAnimation(); }

  @override
  void dispose() { _scan.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => ClipRect(child: Stack(children: [
    widget.child,
    Positioned.fill(child: IgnorePointer(child: AnimatedOpacity(
      opacity: widget.verifying ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      child: LayoutBuilder(builder: (context, constraints) => AnimatedBuilder(animation: _scan, builder: (context, _) {
        final progress = MediaQuery.disableAnimationsOf(context) ? 0.5 : Curves.easeInOut.transform(_scan.value);
        final y = progress * (constraints.maxHeight - 2);
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned(left: 0, right: 0, top: y - 15, height: 32, child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [AppPalette.purple500.withValues(alpha: 0), AppPalette.purple500.withValues(alpha: .08), AppPalette.purple500.withValues(alpha: .35), AppPalette.purple500.withValues(alpha: .08), AppPalette.purple500.withValues(alpha: 0)], stops: const [0, .34375, .5, .65625, 1])))),
          Positioned(left: 0, right: 0, top: y, height: 2, child: const ColoredBox(key: Key('otp-scan-line'), color: AppPalette.purple500)),
        ]);
      })),
    ))),
  ]));
}
