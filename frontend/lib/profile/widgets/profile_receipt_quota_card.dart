// KO: 영수증 스캔 잔여량·한도·초기화 날짜와 진행 바를 표시하고 첫 로딩과 재시도 상태를 그린다. | EN: Displays remaining scans, the quota limit, reset date, and progress bar, along with initial loading and retry states.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../models/user_models.dart';
import 'profile_components.dart';

/// 영수증 사용량과 첫 조회 시의 자리 표시자를 그린다.
class ProfileReceiptQuotaCard extends StatelessWidget {
  const ProfileReceiptQuotaCard({
    super.key,
    required this.quota,
    required this.isLoading,
    required this.onRetry,
  });

  final ReceiptQuota? quota;
  final bool isLoading;
  final VoidCallback onRetry;

  /// 조회 중에도 사용량 카드의 배치를 유지한다.
  @override
  Widget build(BuildContext context) {
    final quota = this.quota;
    final loading = quota == null;
    if (loading && !isLoading) {
      return ProfileSurface(
        radius: AppRadius.xl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unable to load receipt scans.',
              style: AppTypography.bodyMedium,
            ),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
    }
    final resetLabel = Text(
      loading ? 'Resets Sep 30 · no rollover' : _receiptResetLabel(quota.resetsAt),
      style: AppTypography.caption,
    );
    final progress = loading || quota.limit <= 0
        ? 0.0
        : (quota.remaining / quota.limit).clamp(0.0, 1.0);
    return ProfileSurface(
      radius: AppRadius.xl,
      child: Semantics(
        key: const Key('profile-receipt-quota'),
        label: loading ? 'Loading receipt scans' : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Receipt scans left',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textPrimary.withValues(alpha: .70),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: loading ? AppTokens.borderSubtle : AppTokens.background,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                    child: loading
                        ? Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: resetLabel)
                        : resetLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                _scanCount(loading ? null : '${quota.remaining}', '00', AppTypography.displayLarge),
                const SizedBox(width: 6),
                _scanCount(
                  loading ? null : '/ ${quota.limit}',
                  '/ 00',
                  AppTypography.heading2.copyWith(
                    color: AppTokens.textPrimary.withValues(alpha: .55),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.xs),
              child: loading
                  ? const SizedBox(width: double.infinity, height: AppSpacing.sm, child: ColoredBox(color: AppTokens.borderSubtle))
                  : LinearProgressIndicator(
                      value: progress,
                      minHeight: AppSpacing.sm,
                      backgroundColor: AppTokens.background,
                      valueColor: const AlwaysStoppedAnimation(AppTokens.brandPurple),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// 초기화 시각을 기기 날짜로 바꿔 표시한다.
  String _receiptResetLabel(DateTime resetsAt) {
    final local = resetsAt.toLocal();
    final month = const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][local.month - 1];
    return 'Resets $month ${local.day} · no rollover';
  }

  /// 숫자를 받기 전에는 같은 글꼴의 높이와 기준선으로 자리만 잡는다.
  Widget _scanCount(String? value, String placeholder, TextStyle style) {
    if (value != null) return Text(value, style: style);
    return DecoratedBox(
      decoration: BoxDecoration(color: AppTokens.borderSubtle, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: ExcludeSemantics(child: Text(placeholder, style: style.copyWith(color: Colors.transparent))),
    );
  }
}
