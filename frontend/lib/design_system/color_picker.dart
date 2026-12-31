// KO: 카드 색상 팔레트와 선택 표시를 그리고 선택한 색을 상위 폼에 전달한다. | EN: Renders the card color palette and selection indicator and returns the chosen color to the form.

import 'package:flutter/material.dart';

import 'tokens.dart';

/// 결제수단에 사용할 디자인 시스템 색상을 선택한다.
class AppColorPicker extends StatelessWidget {
  const AppColorPicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final Color selected;
  final ValueChanged<Color> onSelected;

  static const colors = [
    AppPalette.accentRed,
    AppPalette.accentOrange,
    AppPalette.accentYellow,
    AppPalette.accentGreen,
    AppPalette.accentTeal,
    AppPalette.accentSky,
    AppPalette.accentBlue,
    AppPalette.accentMagenta,
    AppPalette.accentPink,
    AppPalette.neutral500,
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 236,
    child: Wrap(
      spacing: 14,
      runSpacing: 12,
      children: [
        for (final color in colors)
          Semantics(
            button: true,
            selected: selected == color,
            label: 'Color ${color.toARGB32().toRadixString(16).substring(2)}',
            child: GestureDetector(
              onTap: () => onSelected(color),
              child: Container(
                width: 36,
                height: 36,
                padding: EdgeInsets.all(selected == color ? 4 : 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected == color ? color : Colors.transparent,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected == color ? AppTokens.background : color,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
