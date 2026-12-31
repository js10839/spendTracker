// KO: 첫 영수증 스캔 전에 AI 처리와 스캔 사용량을 설명하고 스캔 또는 수동 입력을 선택하게 한다. | EN: Explains AI processing and scan usage before the first receipt scan and offers scan or manual entry.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../data/users/receipt_quota_state.dart';

enum ReceiptFirstScanAction { scan, enterManually }

/// 첫 스캔 전에 이미지 전송과 월 사용량을 안내한다.
class ReceiptFirstScanSheet extends StatelessWidget {
  const ReceiptFirstScanSheet({super.key, required this.quota});

  final ReceiptQuotaState? quota;

  /// 어두운 배경이 상태바까지 닿도록 루트 내비게이터에서 연다.
  static Future<ReceiptFirstScanAction?> show(
    BuildContext context, {
    required ReceiptQuotaState? quota,
  }) async {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final lifecycle = quota == null
        ? null
        : AppLifecycleListener(onResume: () => unawaited(quota.refresh()));
    try {
      return await showModalBottomSheet<ReceiptFirstScanAction>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: double.infinity),
        barrierColor: AppPalette.neutral950,
        backgroundColor: Colors.transparent,
        builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light.copyWith(
            systemNavigationBarColor: AppTokens.background,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(context),
              ),
              Padding(
                padding: EdgeInsets.only(top: topInset),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ReceiptFirstScanSheet(quota: quota),
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      lifecycle?.dispose();
    }
  }

  /// 서버에서 확인한 월 한도만 첫 스캔 안내 문구에 넣는다.
  Widget _usageNotice(int? limit) {
    final monthlyLimit = limit == null ? '' : ' ($limit a month)';
    return _NoticeRow(
      badge: '1',
      text: "Each scan uses 1 scan$monthlyLimit. Failed scans don't count.",
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.background,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 44),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: AppSpacing.fourXL,
                height: AppSpacing.xs,
                decoration: BoxDecoration(
                  color: AppTokens.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.twoXL),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.lg,
                children: [
                  Text('Before your first scan', style: AppTypography.heading3),
                  const _NoticeRow(
                    badge: 'AI',
                    text:
                        'Your receipt image is sent to an AI service to read the items. It is never used to train models.',
                  ),
                  const _NoticeRow(
                    badge: '!',
                    text:
                        'Cover names, card numbers or addresses if they show on the receipt.',
                  ),
                  if (quota case final state?)
                    ListenableBuilder(
                      listenable: state,
                      builder: (context, _) => _usageNotice(state.quota?.limit),
                    )
                  else
                    _usageNotice(null),
                ],
              ),
            ),
            AppButton(
              label: 'Got it, scan',
              variant: AppButtonVariant.wallet,
              onPressed: () =>
                  Navigator.pop(context, ReceiptFirstScanAction.scan),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Enter manually instead',
              variant: AppButtonVariant.dialogSurface,
              foregroundColor: AppPalette.neutral600,
              onPressed: () =>
                  Navigator.pop(context, ReceiptFirstScanAction.enterManually),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Figma의 원형 표시와 안내 문구를 한 행에 배치한다.
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.badge, required this.text});

  final String badge;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.lg,
    children: [
      ExcludeSemantics(
        child: CircleAvatar(
          radius: AppSpacing.lg,
          backgroundColor: AppTokens.surface,
          child: Text(
            badge,
            style: AppTypography.labelSmall.copyWith(
              color: AppTokens.textAccent,
            ),
          ),
        ),
      ),
      Expanded(
        child: Text(
          text,
          style: AppTypography.bodyMedium.copyWith(
            color: AppPalette.neutral600,
          ),
        ),
      ),
    ],
  );
}
