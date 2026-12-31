// KO: 홈의 첫 달력 조회에서 범례와 선택 날짜 거래 요약 영역을 스켈레톤으로 표시한다. | EN: Shows placeholders for the Home calendar legend and selected-day summary during the initial load.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';

/// 달력 아래 범례와 일별 요약이 들어올 자리를 먼저 표시한다.
class HomeLoadingDetails extends StatelessWidget {
  const HomeLoadingDetails({super.key, required this.simple});

  final bool simple;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PlaceholderBar(width: 220, height: AppSpacing.md),
        if (!simple) ...[
          const SizedBox(height: AppSpacing.xs),
          const _PlaceholderBar(width: 140, height: AppSpacing.md),
        ],
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            border: Border.all(color: AppTokens.borderSubtle),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.sm,
                  children: [
                    _PlaceholderBar(width: 72, height: AppSpacing.xl),
                    _PlaceholderBar(width: 150, height: AppSpacing.md),
                  ],
                ),
              ),
              const _PlaceholderBar(width: 64, height: AppSpacing.twoXL),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 범례와 요약에 동일한 표면색과 둥근 모서리를 사용한다.
class _PlaceholderBar extends StatelessWidget {
  const _PlaceholderBar({required this.width, required this.height});

  final double width, height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppTokens.surface,
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
  );
}
