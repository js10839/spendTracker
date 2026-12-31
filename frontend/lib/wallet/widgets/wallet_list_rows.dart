// KO: 지갑의 결제수단·수입 목록에서 사용하는 추가 행과 공용 아이콘 슬롯을 그린다. | EN: Provides the shared add row and icon swatch used by Wallet payment method and income lists.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 결제수단과 수입 목록에서 같은 추가 행을 사용한다.
class WalletAddRow extends StatelessWidget {
  const WalletAddRow({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return Material(
      color: AppTokens.background,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.lg,
          ),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              WalletRowSwatch(
                background: AppTokens.surface,
                glyph: '+',
                foreground: color,
              ),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.bodyLargeStrong.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 수입 행과 추가 행에 같은 크기의 아이콘 슬롯을 둔다.
class WalletRowSwatch extends StatelessWidget {
  const WalletRowSwatch({
    super.key,
    required this.background,
    required this.glyph,
    required this.foreground,
    this.glyphStyle,
  });

  final Color background;
  final String glyph;
  final Color foreground;
  final TextStyle? glyphStyle;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      glyph,
      style: (glyphStyle ?? AppTypography.heading3).copyWith(color: foreground),
    ),
  );
}
