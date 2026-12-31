// KO: 프로필에서 카드 알림을 활성화하거나 로그아웃하기 전에 사용자 확인을 받는 UI를 연다. | EN: Shows the Profile confirmations for enabling card notifications and signing out.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 카드 알림을 켜기 전에 동의를 받는다.
Future<bool?> showProfileNotificationConsent(BuildContext context) =>
    showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppTokens.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Enable notifications?', style: AppTypography.heading2),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: 'Yes',
                onPressed: () => Navigator.pop(sheetContext, true),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                label: 'No',
                variant: AppButtonVariant.surface,
                onPressed: () => Navigator.pop(sheetContext, false),
              ),
            ],
          ),
        ),
      ),
    );

/// 로그아웃을 실행하기 전에 사용자의 확인을 받는다.
Future<bool?> showProfileLogoutConfirmation(BuildContext context) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTokens.background,
        title: Text('Log out?', style: AppTypography.heading2),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTypography.bodyMedium,
        ),
        actions: [
          AppButton(
            label: 'Log out',
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.surface,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
