import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/design_system/bottom_navigation.dart';
import 'package:spending_tracker/main.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/wallet/income_form_page.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/widgets/home_add_sheet.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });
  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('홈의 + 버튼으로 시트가 올라오고 드래그와 배경 탭으로 닫힌다', (tester) async {
    setSize(tester, const Size(402, 874));
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    await tester.pump();
    expect(find.byKey(const Key('home-add-tooltip')), findsOneWidget);

    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final enteringTop = tester.getTopLeft(find.byType(HomeAddSheet)).dy;
    await tester.pumpAndSettle();
    final restingTop = tester.getTopLeft(find.byType(HomeAddSheet)).dy;
    expect(enteringTop, greaterThan(restingTop));
    expect(find.byKey(const Key('home-add-tooltip')), findsNothing);
    expect(find.text('Scan a receipt'), findsOneWidget);
    expect(find.text('Enter manually'), findsOneWidget);
    expect(find.text('Add income'), findsOneWidget);
    expect(find.textContaining('left'), findsNothing);
    final now = DateTime.now();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    expect(
      find.text('${months[now.month - 1]} ${now.day} · Today'),
      findsOneWidget,
    );

    await tester.dragFrom(Offset(201, restingTop + 14), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.byType(HomeAddSheet), findsNothing);

    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(HomeAddSheet), findsNothing);
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-add-addIncome')));
    await tester.pumpAndSettle();
    expect(find.byType(IncomeFormPage), findsNothing);
    expect(find.text('Create an account to save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('게스트 네 탭의 +는 입력 전에 같은 가입 안내를 연다', (tester) async {
    setSize(tester, const Size(402, 874));
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    appRouter.go('/', extra: const GuestHomeAccess());
    await tester.pumpWidget(const SpendingTrackerApp());
    await tester.pumpAndSettle();
    final nav = find.byType(AppBottomNavigation);
    for (final (tab, index) in [('Home', 0), ('Dashboard', 1), ('Wallet', 3), ('Profile', 4)]) {
      await tester.tap(find.descendant(of: nav, matching: find.text(tab)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bottom-navigation-add')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeAddSheet), findsOneWidget);
      for (final action in HomeAddAction.values) {
        expect(find.byKey(ValueKey('home-add-${action.name}')), findsOneWidget);
      }

      final action = index == 3 ? HomeAddAction.addIncome : HomeAddAction.enterManually;
      await tester.tap(find.byKey(ValueKey('home-add-${action.name}')));
      await tester.pumpAndSettle();
      expect(find.text('Create an account to save'), findsOneWidget);
      expect(find.byType(index == 3 ? IncomeFormPage : ManualEntryPage), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<AppBottomNavigation>(nav).selectedIndex, index);
    }
    expect(tester.takeException(), isNull);
  });

  for (final action in HomeAddAction.values) {
    testWidgets('메뉴 선택 결과 반환: ${action.name}', (tester) async {
      HomeAddAction? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await HomeAddSheet.show(
                    context,
                    date: DateTime(2026, 8, 24),
                    scansUsed: 3,
                    scanLimit: 10,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('home-add-${action.name}')));
      await tester.pumpAndSettle();
      expect(selected, action);
      expect(find.byType(HomeAddSheet), findsNothing);
    });
  }

  for (final size in [const Size(402, 874), const Size(320, 480)]) {
    testWidgets('작은 화면과 큰 글씨에서도 메뉴를 표시한다: $size', (tester) async {
      setSize(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(size.width == 320 ? 1.5 : 1),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: HomeAddSheet(
                  date: DateTime(2026, 8, 24),
                  scansUsed: 3,
                  scanLimit: 10,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aug 24 · Today'), findsOneWidget);
      expect(find.text('3 / 10 used'), findsOneWidget);
      expect(find.text('· 7 left'), findsOneWidget);
      await tester.ensureVisible(find.text('Add income'));
      expect(tester.takeException(), isNull);
    });
  }
}
