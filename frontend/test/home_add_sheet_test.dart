import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/app_router.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/auth/member_bootstrap.dart';
import 'package:spending_tracker/data/users/receipt_quota_state.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/design_system/bottom_navigation.dart';
import 'package:spending_tracker/main.dart';
import 'package:spending_tracker/models/user_models.dart';
import 'package:spending_tracker/home/home_page.dart';
import 'package:spending_tracker/home/manual_entry_page.dart';
import 'package:spending_tracker/home/receipt_scan_page.dart';
import 'package:spending_tracker/home/widgets/home_add_sheet.dart';
import 'package:spending_tracker/wallet/income_form_page.dart';

import 'support/home_fixtures.dart';

/// 계정 전환 뒤 첫 스캔 안내를 다시 표시하는지 검증한다.
class _ScanAccount extends UnconfiguredAuthService {
  _ScanAccount(this.currentUserId);

  @override
  final String currentUserId;
}

/// 안내 시트와 카메라에 같은 회원 한도 데이터를 제공한다.
class _ScanQuota extends UnconfiguredUserRepository implements ReceiptQuotaRepository {
  _ScanQuota([this.remaining = 7]);

  final int remaining;
  @override
  Future<ReceiptQuota> getReceiptQuota() async =>
      ReceiptQuota(remaining: remaining, limit: 15, resetsAt: DateTime(2027));
}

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

  testWidgets('첫 스캔 안내는 확인한 계정에만 기록되고 직접 입력으로도 연결된다', (tester) async {
    setSize(tester, const Size(375, 667));
    SharedPreferences.setMockInitialValues({'home_add_tooltip_seen': true});
    installHomeFixture();
    final auth = AuthService.instance;
    final users = UserRepository.instance;
    addTearDown(() {
      AuthService.instance = auth;
      UserRepository.instance = users;
    });
    AuthService.instance = _ScanAccount('first');
    UserRepository.instance = _ScanQuota();
    await tester.pumpWidget(const MaterialApp(home: HomePage(isMember: true)));
    await tester.pumpAndSettle();

    // 실제 하단 탭의 +에서 스캔 안내로 진입한다.
    Future<void> openScan() async {
      await tester.tap(find.byKey(const Key('bottom-navigation-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-add-scanReceipt')));
      await tester.pumpAndSettle();
    }

    await openScan();
    final title = find.text('Before your first scan');
    expect(title, findsOneWidget);
    expect(find.textContaining('15 a month'), findsOneWidget);
    expect(
      find.ancestor(
        of: title,
        matching: find.byWidgetPredicate((widget) =>
            widget is AnnotatedRegion<SystemUiOverlayStyle> &&
            widget.value.statusBarIconBrightness == Brightness.light),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Enter manually instead'));
    await tester.pumpAndSettle();
    expect(find.byType(ManualEntryPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-back')));
    await tester.pumpAndSettle();
    await openScan();
    expect(title, findsOneWidget);
    await tester.tap(find.text('Got it, scan'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptScanPage), findsOneWidget);
    expect(find.text('7 scans left'), findsOneWidget);
    await tester.tap(find.byTooltip('Close camera'));
    await tester.pumpAndSettle();
    await openScan();
    expect(title, findsNothing);
    expect(find.byType(ReceiptScanPage), findsOneWidget);
    await tester.tap(find.byTooltip('Close camera'));
    await tester.pumpAndSettle();
    AuthService.instance = _ScanAccount('second');
    await openScan();
    expect(title, findsOneWidget);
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
      final auth = AuthService.instance;
      final users = UserRepository.instance;
      AuthService.instance = _ScanAccount('member');
      UserRepository.instance = _ScanQuota(12);
      addTearDown(() {
        AuthService.instance = auth;
        UserRepository.instance = users;
      });
      final quota = ReceiptQuotaState.current!;
      unawaited(quota.refresh());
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
                  quota: quota,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aug 24 · Today'), findsOneWidget);
      expect(find.text('3 / 15 used'), findsOneWidget);
      expect(find.text('· 12 left'), findsOneWidget);
      await tester.ensureVisible(find.text('Add income'));
      expect(tester.takeException(), isNull);
    });
  }
}
