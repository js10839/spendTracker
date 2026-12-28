import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
// ignore: implementation_imports
import 'package:flutter_svg/src/utilities/compute.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/design_system/tokens.dart';

void main() {
  testWidgets('Figma 아이콘 50개를 모든 지원 크기에서 로딩하고 렌더링한다', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    expect(AppIconData.values.length, 50);
    expect(
      AppIconData.values.map((icon) => icon.assetPath).toSet(),
      hasLength(50),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final icon in AppIconData.values)
                Row(
                  children: [
                    for (final size in [16.0, 20.0, 24.0])
                      AppIcon(icon, size: size),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    // 실제 번들에서 모든 SVG를 디코딩해 누락·손상·파싱 오류를 확인한다.
    await tester.runAsync(() async {
      await Future.wait(
        tester
            .widgetList<SvgPicture>(find.byType(SvgPicture))
            .map(
              (picture) async => await picture.bytesLoader.loadBytes(
                tester.element(find.byWidget(picture)),
              ),
            ),
      );
    });
    await tester.pumpAndSettle();
    expect(find.byType(AppIcon), findsNWidgets(150));
    expect(tester.takeException(), isNull);
    for (final element in find.byType(AppIcon).evaluate()) {
      final icon = element.widget as AppIcon;
      expect(tester.getSize(find.byWidget(icon)), Size.square(icon.size));
    }
  });

  testWidgets('릴리스처럼 별도 isolate에서 아이콘을 컴파일한다', (tester) async {
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: _FutureHoldingIconBundle(),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: AppIcon(AppIconData.wallet),
        ),
      ),
    );

    final picture = find.byType(SvgPicture);
    final loader = tester.widget<SvgPicture>(picture).bytesLoader;
    final context = tester.element(picture);
    final previousComputeMode = debugRunComputeInline;
    addTearDown(() {
      debugRunComputeInline = previousComputeMode;
      svg.cache.clear();
    });

    // 먼저 렌더링된 아이콘의 캐시를 비워 실제 isolate 컴파일을 검증한다.
    svg.cache.clear();
    debugRunComputeInline = false;
    final bytes = await tester.runAsync(() => loader.loadBytes(context));
    expect(bytes?.lengthInBytes, greaterThan(0));
  });

  testWidgets('테마 색상과 명시한 색상, 접근성 라벨을 적용한다', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: IconTheme(
          data: IconThemeData(color: AppTokens.brandPurple),
          child: Row(
            children: [
              AppIcon(AppIconData.wallet, semanticLabel: '지갑'),
              AppIcon(AppIconData.check, color: AppTokens.statusDanger),
            ],
          ),
        ),
      ),
    );
    final pictures = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .toList();
    expect(
      pictures[0].colorFilter,
      const ColorFilter.mode(AppTokens.brandPurple, BlendMode.srcIn),
    );
    expect(
      pictures[1].colorFilter,
      const ColorFilter.mode(AppTokens.statusDanger, BlendMode.srcIn),
    );
    expect(find.bySemanticsLabel('지갑'), findsOneWidget);
    semantics.dispose();
  });
}

/// 실제 번들처럼 isolate로 전달할 수 없는 Future를 보관한다.
class _FutureHoldingIconBundle extends Fake implements AssetBundle {
  final _pending = Completer<void>();

  /// SVG 원문을 즉시 반환해 테스트가 번들 I/O에 의존하지 않게 한다.
  @override
  Future<String> loadString(String key, {bool cache = true}) {
    assert(!_pending.isCompleted);
    return SynchronousFuture(
      '<svg width="12" height="12"><rect width="12" height="12"/></svg>',
    );
  }
}
