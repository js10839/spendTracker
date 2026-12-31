// KO: 대시보드의 Income vs. spending 전환에 쓰는 애니메이션 시간과 곡선, 동작 줄이기 처리를 정의한다. | EN: Defines Income vs. spending transition durations and curves and applies the device's reduced-motion preference.

import 'package:flutter/material.dart';

const dashboardEaseInOut = Cubic(.42, 0, .58, 1);
const dashboardCashFlowDuration = Duration(milliseconds: 250);

Duration dashboardDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
