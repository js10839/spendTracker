import 'dart:ui' show Color;

/// 대시보드 응답의 HEX 색상을 검증하고 변환한다.
Color parseDashboardColor(String hex) {
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
    throw const FormatException('Invalid dashboard color');
  }
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}
