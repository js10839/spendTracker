import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';

/// 지갑 편집 헤더의 삭제 아이콘에 충분한 터치 영역을 제공한다.
class WalletDeleteButton extends StatelessWidget {
  const WalletDeleteButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 52,
    child: IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: AppTrashIcon.toolbar(
        color: onPressed == null
            ? AppTokens.textDisabled
            : AppTokens.textPrimary,
      ),
    ),
  );
}
