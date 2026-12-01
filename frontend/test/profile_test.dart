import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/profile/profile_page.dart';

/// 실제 인증 서버 없이 로그아웃의 성공과 실패를 제어한다.
class _Auth implements AuthService, SignOutService {
  bool fail = false;
  int calls = 0;
  @override
  String? get currentEmail => 'test@example.com';
  @override
  String? get currentUserId => 'user';
  @override
  bool get hasCurrentUsableSession => true;
  @override
  Object? get currentSessionIdentity => null;
  @override
  Future<void> signOut() async { calls++; if (fail) throw Exception('offline'); }
  @override
  Future<bool> hasUsableSession() async => true;
  @override
  Future<bool> refreshUsableSession() async => true;
  @override
  Future<void> sendCode(String email) async {}
  @override
  Future<void> verifyCode(String email, String code) async {}
}

void main() {
  testWidgets('계정 이메일은 행의 오른쪽 끝에 정렬된다', (tester) async {
    final old = AuthService.instance;
    AuthService.instance = _Auth();
    addTearDown(() => AuthService.instance = old);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final email = find.text('test@example.com');
    final row = find.ancestor(of: email, matching: find.byType(Row)).first;
    expect(tester.getRect(email).right, closeTo(tester.getRect(row).right, 0.1));
    expect(tester.widget<Text>(email).textAlign, TextAlign.right);
  });

  testWidgets('로그아웃은 확인 후 세션 종료에 성공했을 때만 이동한다', (tester) async {
    SharedPreferences.setMockInitialValues({'card_reminders_enabled_user': true});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const notifications = MethodChannel('dexterous.com/flutter/local_notifications');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(notifications, (call) async => call.method == 'initialize' ? true : null);
    final old = AuthService.instance;
    final auth = _Auth();
    AuthService.instance = auth;
    final router = GoRouter(initialLocation: '/', routes: [GoRoute(path: '/', builder: (_, _) => const ProfilePage(isMember: true)), GoRoute(path: '/onboarding', builder: (_, _) => const Scaffold(body: Text('Onboarding')))]);
    addTearDown(() { AuthService.instance = old; router.dispose(); TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(notifications, null); });
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.calls, 0);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    auth.fail = true;
    await tester.tap(find.text('Log out').last);
    await tester.pumpAndSettle();
    expect(find.text('Unable to log out. Please try again.'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('card_reminders_enabled_user'), isTrue);
    expect(find.text('Onboarding'), findsNothing);
    auth.fail = false;
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out').last);
    await tester.pumpAndSettle();
    expect(find.text('Onboarding'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('card_reminders_enabled_user'), isTrue);
  });
  testWidgets('알림 동의에 따라 시트 또는 빈 내역을 열고 게스트는 비활성화한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final old = AuthService.instance;
    AuthService.instance = _Auth();
    addTearDown(() => AuthService.instance = old);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pumpAndSettle();
    expect(find.text('Enable notifications?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('card_reminders_enabled_user'), isNull);
    await (await SharedPreferences.getInstance()).setBool('card_reminders_enabled_user', true);
    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('뒤로 가기'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: false)));
    final button = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.notifications_none));
    expect(button.onPressed, isNull);
  });

}
