// KO: 회원·게스트 상단 정보와 회원 닉네임의 인라인 편집란, 알림 진입 아이콘을 표시한다. | EN: Renders the member or guest header, inline nickname editor, and notification entry point.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 인증 여부에 따른 상단 프로필 정보와 닉네임 입력란을 표시한다.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.isMember,
    required this.nickname,
    required this.nicknameController,
    required this.editingNickname,
    required this.savingNickname,
    required this.onEditNickname,
    required this.onSaveNickname,
    required this.onOpenNotifications,
  });

  final bool isMember, editingNickname, savingNickname;
  final String? nickname;
  final TextEditingController nicknameController;
  final VoidCallback onEditNickname;
  final ValueChanged<String> onSaveNickname;
  final VoidCallback? onOpenNotifications;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      CircleAvatar(
        radius: 26,
        backgroundColor: isMember
            ? AppTokens.brandPurple
            : AppTokens.surface,
        child: isMember
            ? Text(
                (nickname?.trim().isNotEmpty ?? false) ? nickname!.trim().characters.first.toUpperCase() : '?',
                style: AppTypography.heading3.copyWith(
                  color: AppTokens.textInverse,
                ),
              )
            : const AppIcon(
                AppIconData.userCircleSingle,
                size: 24,
                color: AppTokens.textSecondary,
              ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: editingNickname
                      ? AppInput(controller: nicknameController, hintText: '이름 설정', autofocus: true, onSubmitted: onSaveNickname)
                      : Text(
                          isMember ? ((nickname?.trim().isNotEmpty ?? false) ? nickname! : '이름 설정') : 'Guest',
                          style: AppTypography.heading3,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                if (isMember) ...[
                  const SizedBox(width: AppSpacing.sm),
                  InkWell(
                    key: const Key('profile-nickname-action'),
                    onTap: savingNickname ? null : (editingNickname ? () => onSaveNickname(nicknameController.text) : onEditNickname),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: AppTokens.surface,
                      child: AppIcon(
                        editingNickname ? AppIconData.check : AppIconData.pencilChubby,
                        size: 16,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (isMember)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text.rich(
                  TextSpan(
                    style: AppTypography.caption,
                    children: [
                      const TextSpan(text: 'Free plan'),
                      TextSpan(
                        text: ' · USD',
                        style: TextStyle(color: AppTokens.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppPalette.accentOrange,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('Not signed in', style: AppTypography.caption),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (isMember)
        IconButton(
          onPressed: onOpenNotifications,
          style: IconButton.styleFrom(
            backgroundColor: AppTokens.surface,
            fixedSize: const Size(44, 44),
          ),
          tooltip: 'Notifications',
          icon: const AppIcon(AppIconData.ringingBellNotification, size: 20),
        ),
    ],
  );
}
