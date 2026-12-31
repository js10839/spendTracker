// KO: 대시보드의 캐러셀과 차트에 쓰는 결제수단 색상을 API의 HEX 문자열에서 변환한다. | EN: Converts API hex payment-method colors for Dashboard carousel cards and charts.

import 'dart:ui' show Color;

/// 대시보드 응답의 HEX 색상을 검증하고 변환한다.
Color parseDashboardColor(String hex) {
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) {
    throw const FormatException('Invalid dashboard color');
  }
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}
