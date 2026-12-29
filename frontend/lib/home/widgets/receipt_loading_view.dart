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
  List<double> _rowWidths = [110, 130, 150, 170]..shuffle();
  double _lastProgress = 0;
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  @override
  void initState() {
    super.initState();
    _motion.addListener(_shuffleOnRepeat);
  }

  void _shuffleOnRepeat() {
    if (_motion.value < _lastProgress) {
      final shuffled = List<double>.of(_rowWidths);
      // 직전 배치와 같은 순서가 나오면 다시 섞는다.
      do {
        shuffled.shuffle();
      } while (shuffled.indexed.every(
        (entry) => entry.$2 == _rowWidths[entry.$1],
      ));
      setState(() => _rowWidths = shuffled);
    }
    _lastProgress = _motion.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = 1;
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
                            _ReceiptSkeleton(
                              motion: _motion,
                              widths: _rowWidths,
                            ),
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
  const _ReceiptSkeleton({required this.motion, required this.widths});

  final Animation<double> motion;
  final List<double> widths;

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
        // 행이 접히는 동안에도 카드와 하단 안내의 위치는 유지한다.
        child: SizedBox(
          height: 168,
          child: AnimatedBuilder(
            animation: motion,
            builder: (context, child) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < 4; index++) _animatedRow(index),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _animatedRow(int index) {
    // 네 행이 펼쳐진 뒤 잠시 유지하고 첫 행부터 다시 시작한다.
    final progress = Interval(
      index * 0.18,
      index * 0.18 + 0.28,
      curve: Curves.easeInOut,
    ).transform(motion.value);
    return ClipRect(
      child: Align(
        key: ValueKey('receipt-skeleton-row-$index'),
        alignment: Alignment.topCenter,
        heightFactor: progress,
        child: Opacity(
          opacity: progress,
          child: Padding(
            padding: EdgeInsets.only(top: index > 0 ? AppSpacing.lg : 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(widths[index], 12),
                      const SizedBox(height: AppSpacing.sm),
                      _bar(50, 10),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                _bar(46, 12),
              ],
            ),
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
