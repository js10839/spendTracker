import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/design_system/swipe_actions.dart';
import 'package:spending_tracker/navigation/swipe_back.dart';

void main() {
  testWidgets('오른쪽 스와이프만 처리하고 세로·대각선 이동은 무시한다', (tester) async {
    var backs = 0;
    await tester.pumpWidget(MaterialApp(home: SwipeBack(onBack: () => backs++, child: const Scaffold(body: SizedBox.expand()))));
    await tester.drag(find.byType(Scaffold), const Offset(140, 0));
    await tester.pump();
    expect(backs, 1);
    await tester.drag(find.byType(Scaffold), const Offset(0, 140));
    await tester.drag(find.byType(Scaffold), const Offset(100, 100));
    await tester.drag(find.byType(Scaffold), const Offset(-140, 0));
    await tester.pump();
    expect(backs, 1);
  });

  testWidgets('안쪽 거래 행과 달력 가로 제스처가 뒤로 가기보다 우선한다', (tester) async {
    var backs = 0;
    await tester.pumpWidget(MaterialApp(home: SwipeBack(onBack: () => backs++, child: Scaffold(body: Column(children: [
      Expanded(child: AppSwipeActionsGroup(child: AppSwipeActions(itemId: 'a', actions: const [Text('Action')], child: Container(key: const Key('row'), color: Colors.white)))),
      Expanded(child: PageView(children: [Container(key: const Key('page-a'), color: Colors.white), Container(key: const Key('page-b'), color: Colors.grey)])),
    ])))));
    await tester.drag(find.byKey(const Key('row')), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(find.text('Action'), findsOneWidget);
    await tester.drag(find.byKey(const Key('row')), const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(backs, 0);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(backs, 0);
  });

  testWidgets('세로 스크롤과 대각선 스크롤은 뒤로 가기를 실행하지 않는다', (tester) async {
    var backs = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: SwipeBack(onBack: () => backs++, child: Scaffold(body: ListView(controller: controller, children: [for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('Item $i'))])))));
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    await tester.drag(find.byType(ListView), const Offset(60, -140));
    await tester.pumpAndSettle();
    expect(backs, 0);
  });

  testWidgets('뒤로 갈 수 없는 최상위에서는 스와이프해도 화면을 유지한다', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final observer = SwipeBackRouteObserver();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, navigatorObservers: [observer], builder: (context, child) => SwipeBack(onBack: () {
      final navigator = navigatorKey.currentState;
      if (observer.current is PageRoute && (navigator?.canPop() ?? false)) navigator!.maybePop();
    }, child: child!), home: const Scaffold(body: SizedBox.expand(child: Text('Root')))));
    await tester.drag(find.byType(Scaffold), const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(find.text('Root'), findsOneWidget);
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: SizedBox.expand(child: Text('Child')))));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scaffold).last, const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(find.text('Root'), findsOneWidget);
    expect(find.text('Child'), findsNothing);
  });
}
