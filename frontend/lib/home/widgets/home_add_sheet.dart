// KO: 하단 추가 버튼으로 여는 시트에서 영수증 스캔, 수동 지출, 수입 등록 중 하나를 선택하게 한다. | EN: Presents receipt scan, manual expense, and income actions when the shared bottom-bar add button is tapped.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/users/receipt_quota_state.dart';
import '../../models/user_models.dart';
import '../../design_system/app_icon.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../home_format.dart';

enum HomeAddAction { scanReceipt, enterManually, addIncome }

/// 추가 방법을 선택하면 호출 화면에 결과를 돌려주는 바텀 시트다.
class HomeAddSheet extends StatelessWidget {
  const HomeAddSheet({
    super.key,
    required this.date,
    this.quota,
  });

  final DateTime date;
  final ReceiptQuotaState? quota;

  /// 추가 메뉴를 열 때와 메뉴가 열린 상태에서 앱으로 돌아올 때 잔여량을 읽는다.
  static Future<HomeAddAction?> show(
    BuildContext context, {
    required DateTime date,
    ReceiptQuotaState? quota,
  }) async {
    unawaited(quota?.refresh());
    final lifecycle = quota == null
        ? null
        : AppLifecycleListener(onResume: () => unawaited(quota.refresh()));
    try {
      return await showModalBottomSheet<HomeAddAction>(
        context: context,
        useRootNavigator: true,
        sheetAnimationStyle: const AnimationStyle( // Flutter SDK 기본값: 250ms, 200ms
          duration: Duration(milliseconds: 250),        // 올라오는 시간
          reverseDuration: Duration(milliseconds: 200), // 내려가는 시간
        ),
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: AppTokens.overlayDim,
        builder: (_) =>
            HomeAddSheet(date: date, quota: quota),
      );
    } finally {
      lifecycle?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('home-add-sheet'),
    color: AppTokens.background,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    clipBehavior: Clip.antiAlias,
    child: SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          // Figma의 하단 여백 안에 기기 홈 인디케이터 공간을 포함한다.
          42 +
              (MediaQuery.viewPaddingOf(context).bottom - 34).clamp(
                0,
                double.infinity,
              ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTokens.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 0, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text('Add to today', style: AppTypography.heading3),
                  Text(
                    '${homeMonths[date.month - 1]} ${date.day} · Today',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            _option(
              context,
              action: HomeAddAction.scanReceipt,
              title: 'Scan a receipt',
              subtitle: 'AI splits it into items',
              icon: AppIconData.camera1,
              usage: true,
            ),
            _option(
              context,
              action: HomeAddAction.enterManually,
              title: 'Enter manually',
              subtitle: 'Add items, tax and tip yourself',
              icon: AppIconData.pencilChubby,
            ),
            _option(
              context,
              action: HomeAddAction.addIncome,
              title: 'Add income',
              subtitle: 'Paycheck, cashback, and other income',
              icon: AppIconData.dollarCoin,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _option(
    BuildContext context, {
    required HomeAddAction action,
    required String title,
    required String subtitle,
    required AppIconData icon,
    bool usage = false,
  }) => InkWell(
    key: ValueKey('home-add-${action.name}'),
    onTap: () => Navigator.of(context).pop(action),
    borderRadius: BorderRadius.circular(AppRadius.sm),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Row(
        spacing: 14,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: action == HomeAddAction.addIncome
                  ? AppTokens.brandLime
                  : AppTokens.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(child: AppIcon(icon, color: AppTokens.textPrimary)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(title, style: AppTypography.bodyLargeStrong),
                Text(
                  subtitle,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppTokens.textSecondary,
                  ),
                ),
                if (quota case final state? when usage)
                  ListenableBuilder(
                    listenable: state,
                    builder: (context, _) {
                      final current = state.quota;
                      return current == null || current.limit <= 0 ? const SizedBox.shrink() : _scanUsage(current);
                    },
                  ),
              ],
            ),
          ),
          const AppIcon(
            AppIconData.chevronRight,
            size: 16,
            color: AppTokens.textDisabled,
          ),
        ],
      ),
    ),
  );

  /// 서버가 반환한 현재 사용량과 잔여량을 표시한다.
  Widget _scanUsage(ReceiptQuota quota) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 80,
          height: 6,
          child: LinearProgressIndicator(
            value: ((quota.limit - quota.remaining) / quota.limit).clamp(0, 1),
            backgroundColor: AppTokens.surface,
            color: AppTokens.brandPurple,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        Text(
          '${quota.limit - quota.remaining} / ${quota.limit} used',
          style: AppTypography.labelSmall.copyWith(
            color: AppPalette.neutral600,
          ),
        ),
        Text(
          '· ${quota.remaining} left',
          style: AppTypography.labelSmall.copyWith(color: AppTokens.textAccent),
        ),
      ],
    ),
  );
}
