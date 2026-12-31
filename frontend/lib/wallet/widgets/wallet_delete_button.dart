// KO: 지갑 카드·수입 편집 화면의 헤더에 접근성 라벨과 터치 영역을 갖춘 공용 삭제 버튼을 표시한다. | EN: Renders a shared Wallet edit-header delete button with an accessible label and consistent tap target.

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
