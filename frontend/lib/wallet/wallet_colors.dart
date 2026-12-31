// KO: 지갑 목록과 카드 폼에서 사용하는 서버 RGB 색상 문자열을 Flutter 표시 색상으로 변환한다. | EN: Converts server RGB strings to Flutter colors for the Wallet list and card form.

import 'package:flutter/material.dart';

/// 서버의 RGB 문자열을 표시 색상으로 변환한다.
Color walletCardColor(String value) =>
    Color(int.parse(value.substring(1), radix: 16) | 0xFF000000);
