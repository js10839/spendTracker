// KO: 여러 화면과 입력 행이 공통으로 쓰는 아래쪽 꺾쇠 아이콘을 렌더링한다. | EN: Renders the shared downward chevron used by controls and field rows.

import 'package:flutter/material.dart';

import 'app_icon.dart';
import 'tokens.dart';

/// 피그마의 26px 터치 영역 안에 아래 방향 화살표를 가운데 배치한다.
class AppChevronDown extends StatelessWidget {
  const AppChevronDown({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 26,
    height: 26,
    child: const Center(
      child: AppIcon(AppIconData.chevronDown, color: AppTokens.textPrimary),
    ),
  );
}
