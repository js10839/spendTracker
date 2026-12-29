import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/dashboard/dashboard_page.dart';
import 'package:spending_tracker/design_system/tokens.dart';

void main() {
  testWidgets('대시보드 상단과 하단 오버스크롤의 배경색과 상태바 대비를 유지한다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    const boundaryKey = Key('dashboard-paint-boundary');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: RepaintBoundary(key: boundaryKey, child: DashboardPage(isMember: false)),
    ));
    await tester.pumpAndSettle();
    final background = find.byKey(const Key('dashboard-status-background'));
    final scrollView = find.byType(CustomScrollView);
    final scroll = tester.widget<CustomScrollView>(scrollView).controller!;
    final region = find.ancestor(of: background, matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>)).first;

    /// 드래그를 놓기 전에 노출된 여백 픽셀을 읽는다.
    Future<Color?> paintedColor(Offset point) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundaryKey));
      final local = boundary.globalToLocal(point);
      return tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          final i = (local.dy.floor() * image.width + local.dx.floor()) * 4;
          return Color.fromARGB(rgba.getUint8(i + 3), rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2));
        } finally {
          image.dispose();
        }
      });
    }

    Color color() => (tester.widget<AnimatedContainer>(background).decoration! as BoxDecoration).color!;
    SystemUiOverlayStyle overlay() => tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(region).value;
    expect(color(), AppTokens.brandPurple);
    expect(overlay().statusBarBrightness, Brightness.dark);
    expect(overlay().statusBarIconBrightness, Brightness.light);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppTokens.background);

    final viewport = tester.getRect(scrollView);
    final topDrag = await tester.startGesture(viewport.topCenter + const Offset(0, 40));
    await topDrag.moveBy(const Offset(0, 120));
    await tester.pump();
    expect(scroll.position.pixels, lessThan(scroll.position.minScrollExtent - 5));
    expect(await paintedColor(viewport.topCenter + const Offset(0, 4)), AppTokens.brandPurple);
    await topDrag.up();
    await tester.pumpAndSettle();

    await tester.drag(scrollView, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(color(), AppTokens.background);
    expect(tester.widget<AnimatedContainer>(background).duration, const Duration(milliseconds: 200));
    expect(overlay().statusBarBrightness, Brightness.light);
    expect(overlay().statusBarIconBrightness, Brightness.dark);
    expect(await paintedColor(viewport.centerLeft + const Offset(4, 0)), AppTokens.background);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final bottomDrag = await tester.startGesture(viewport.bottomCenter - const Offset(0, 60));
    // 반기 차트 위에서는 첫 이동으로 가로·세로 제스처 방향을 먼저 결정한다.
    await bottomDrag.moveBy(const Offset(0, -40));
    await bottomDrag.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(scroll.position.pixels, greaterThan(scroll.position.maxScrollExtent + 5));
    expect(await paintedColor(viewport.bottomCenter - const Offset(0, 4)), AppTokens.background);
    expect(color(), AppTokens.background);
    await bottomDrag.up();
    await tester.pumpAndSettle();
    expect(color(), AppTokens.background);
    scroll.jumpTo(scroll.position.minScrollExtent);
    await tester.pumpAndSettle();
    expect(color(), AppTokens.brandPurple);
    expect(tester.takeException(), isNull);
  });
}
