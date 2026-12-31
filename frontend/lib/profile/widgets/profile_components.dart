// KO: 프로필에서 반복되는 카드 표면, 바로가기 타일, 아이콘과 설명이 있는 안내 행을 제공한다. | EN: Provides Profile-specific card surfaces, shortcut tiles, and informational rows with icons.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 프로필에서 반복되는 표면과 여백이다.
class ProfileSurface extends StatelessWidget {
  const ProfileSurface({
    super.key,
    required this.child,
    this.radius = AppRadius.lg,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: AppTokens.surface,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

/// 프로필의 바로가기 타일이다.
class ProfileTile extends StatelessWidget {
  const ProfileTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final AppIconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: title == 'Go Pro'
                  ? AppTokens.brandLime
                  : AppTokens.background,
              child: AppIcon(icon, color: AppTokens.textPrimary, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: AppTypography.bodyLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

/// 아이콘과 두 줄 설명이 있는 프로필 안내 행이다.
class ProfileNotice extends StatelessWidget {
  const ProfileNotice({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final AppIconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => ProfileSurface(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: AppTokens.background,
          child: AppIcon(icon, color: AppTokens.textPrimary, size: 20),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.bodyLarge),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textBody,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
