import 'package:flutter/material.dart';

/// 서버의 RGB 문자열을 표시 색상으로 변환한다.
Color walletCardColor(String value) =>
    Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
