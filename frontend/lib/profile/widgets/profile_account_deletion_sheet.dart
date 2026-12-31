// KO: 계정 삭제의 위험을 안내하는 바텀시트를 열고 확인 후 서버 삭제와 기기 세션 정리를 진행한다. | EN: Shows a destructive account confirmation sheet and coordinates server deletion and local session cleanup after confirmation.

import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../../data/users/user_repository.dart';
import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../notifications/card_reminders.dart';

/// 삭제 확인을 받은 뒤 서버 삭제와 기기 세션 정리를 순서대로 진행한다.
Future<void> showProfileAccountDeletionSheet(
  BuildContext context, {
  required VoidCallback onDeleted,
}) async {
  var deleting = false;
  var deleted = false;
  String? error;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: false,
    backgroundColor: AppTokens.background,
    barrierColor: AppTokens.overlayDim,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, updateSheet) => PopScope(
        canPop: !deleting && !deleted,
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              10,
              AppSpacing.xl,
              MediaQuery.paddingOf(sheetContext).bottom > 40
                  ? MediaQuery.paddingOf(sheetContext).bottom
                  : 40,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppTokens.borderSubtle,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const AppDestructiveWarningBadge(),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Delete your account?',
                  textAlign: TextAlign.center,
                  style: AppTypography.heading2,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  "This permanently deletes all your expenses, cards, categories and receipt images. This can't be undone.",
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppTokens.textSecondary,
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.statusDanger,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.twoXL),
                AppButton(
                  label: deleted ? 'Try again' : 'Yes, delete everything',
                  variant: AppButtonVariant.danger,
                  labelStyle: AppButtonLabelStyle.regular,
                  onPressed: deleting
                      ? null
                      : () async {
                          updateSheet(() {
                            deleting = true;
                            error = null;
                          });
                          try {
                            final auth = AuthService.instance;
                            final userId = auth.currentUserId;
                            if (auth is! SignOutService) {
                              throw StateError('Sign out is unavailable');
                            }
                            if (!deleted) {
                              final repository = UserRepository.instance;
                              if (repository is! AccountDeletionRepository) {
                                throw StateError(
                                  'Account deletion is unavailable',
                                );
                              }
                              await (repository as AccountDeletionRepository)
                                  .deleteAccount();
                              deleted = true;
                            }
                            await (auth as SignOutService).signOut();
                            if (userId != null) {
                              try {
                                await CardReminders.instance.clear(userId);
                              } catch (_) {
                                debugPrint(
                                  'Unable to clear reminders after account deletion.',
                                );
                              }
                            }
                            onDeleted();
                          } catch (_) {
                            if (sheetContext.mounted) {
                              updateSheet(
                                () => error = deleted
                                    ? 'Account deleted. Please try again to sign out.'
                                    : 'Unable to delete your account. Please try again.',
                              );
                            }
                          } finally {
                            if (sheetContext.mounted) {
                              updateSheet(() => deleting = false);
                            }
                          }
                        },
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: 'No, keep my account',
                  variant: AppButtonVariant.white,
                  labelStyle: AppButtonLabelStyle.regular,
                  onPressed: deleting || deleted
                      ? null
                      : () => Navigator.pop(sheetContext),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
