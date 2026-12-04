import 'package:flutter/material.dart';
import '../design_system/tokens.dart';

const dashboardEaseInOut = Cubic(.42, 0, .58, 1);
const dashboardPeriodDuration = Duration(milliseconds: 350);
const dashboardCashFlowDuration = Duration(milliseconds: 250);
const dashboardSpendingDuration = Duration(milliseconds: 300);

const dashboardDetailOrigin = 'dashboard-detail';

Duration dashboardDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

Future<T?> pushDashboardDetail<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return Navigator.of(context, rootNavigator: true).push<T>(
    MaterialPageRoute<T>(
      builder: (context) => Scaffold(
        backgroundColor: AppTokens.background,
        appBar: AppBar(
          title: Text(title),
          backgroundColor: AppTokens.background,
        ),
        body: SafeArea(top: false, child: Builder(builder: builder)),
      ),
    ),
  );
}
