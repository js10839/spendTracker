import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 사진 업로드와 분석을 기다리는 동안 표시하는 Figma 로딩 화면.
class ReceiptLoadingView extends StatefulWidget {
  const ReceiptLoadingView({super.key});

  @override
  State<ReceiptLoadingView> createState() => _ReceiptLoadingViewState();
}

class _ReceiptLoadingViewState extends State<ReceiptLoadingView>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        key: const Key('receipt-loading-page'),
        backgroundColor: AppTokens.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(
                          top: constraints.maxHeight < 700 ? 60 : 120,
                        ),
                        child: Column(
                          children: [
                            ExcludeSemantics(
                              child: SizedBox.square(
                                dimension: 56,
                                child: CircularProgressIndicator(
                                  key: const Key('receipt-loading-spinner'),
                                  color: AppTokens.brandPurple,
                                  strokeWidth: 5,
                                  value: MediaQuery.disableAnimationsOf(context)
                                      ? 0.75
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(height: 42),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                'Reading your receipt…',
                                style: AppTypography.heading2,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              'Splitting items and sorting categories.\n'
                              'This usually takes 5–10 seconds.',
                              style: AppTypography.bodyLarge.copyWith(
                                color: AppTokens.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 52),
                            _ReceiptSkeleton(motion: _motion),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.twoXL),
                        child: Text(
                          "You can leave — we'll keep it as a draft for 7 days.",
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppTokens.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReceiptSkeleton extends StatelessWidget {
  const _ReceiptSkeleton({required this.motion});

  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        key: const Key('receipt-loading-skeleton'),
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppTokens.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment(-3 + motion.value * 6, 0),
              end: Alignment(-1 + motion.value * 6, 0),
              colors: const [
                Color(0x00FFFFFF),
                Color(0xB3FFFFFF),
                Color(0x00FFFFFF),
              ],
            ).createShader(bounds),
            child: child,
          ),
          child: Column(
            children: [
              for (var index = 0; index < 4; index++) ...[
                if (index > 0) const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bar(110 + index * 20, 12),
                          const SizedBox(height: AppSpacing.sm),
                          _bar(50, 10),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    _bar(46, 12),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(double width, double height) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppPalette.neutral200,
      borderRadius: BorderRadius.circular(4),
    ),
  );
}
