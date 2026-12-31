// KO: 프로필 Account 영역의 이메일과 복구 메뉴, 로그아웃, 계정 삭제 행을 배치한다. | EN: Lays out the email, recovery menu, sign-out, and account deletion rows in the Profile Account section.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import 'profile_components.dart';

/// 계정 정보와 계정 관리 작업을 한 목록에 표시한다.
class ProfileAccountSection extends StatelessWidget {
  const ProfileAccountSection({
    super.key,
    required this.email,
    required this.onRecover,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  final String email;
  final VoidCallback onRecover, onDeleteAccount;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    padding: const EdgeInsets.only(
      top: AppSpacing.lg,
      left: AppSpacing.xl,
      right: AppSpacing.xl,
      bottom: 6,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACCOUNT',
          style: AppTypography.captionEyebrow.copyWith(
            color: AppTokens.textAccent,
          ),
        ),
        _ProfileRow(
          title: 'Email',
          trailing: email,
          onTap: null,
        ),
        _ProfileRow(
          title: 'Recover a deleted transaction',
          onTap: onRecover,
        ),
        _ProfileRow(title: 'Log out', onTap: onSignOut),
        _ProfileRow(title: 'Delete account', onTap: onDeleteAccount),
      ],
    ),
  );
}

/// 프로필 설정 목록의 한 행이다.
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.title, this.trailing, this.onTap});
  final String title;
  final String? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: title == 'Delete account'
            ? null
            : const Border(bottom: BorderSide(color: AppTokens.borderSubtle)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          if (trailing != null) ...[
            Text(title, style: AppTypography.bodyLarge),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                trailing!,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
            ),
          ] else ...[
            Expanded(
              child: Text(
                title,
                style: AppTypography.bodyLarge.copyWith(
                  color: title == 'Delete account'
                      ? AppTokens.statusDanger
                      : AppTokens.textPrimary,
                ),
              ),
            ),
            if (title != 'Delete account')
              const AppIcon(
                AppIconData.chevronRight,
                size: 16,
                color: AppTokens.textSecondary,
              ),
          ],
        ],
      ),
    ),
  );
}
