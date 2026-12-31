import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/home/widgets/home_add_sheet.dart';
import 'package:spending_tracker/profile/profile_page.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/models/user_models.dart';
import 'package:spending_tracker/core/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 사용량 응답과 일시적인 조회 실패를 제어한다.
class _QuotaUsers implements UserRepository, ReceiptQuotaRepository, AccountDeletionRepository {
  bool fail = false;
  bool deleteFail = false;
  int deleteCalls = 0;
  ReceiptQuota quota = ReceiptQuota(remaining: 7, limit: 10, resetsAt: DateTime.utc(2026, 9, 1));
  Completer<ReceiptQuota>? pendingQuota;
  @override
  Future<ReceiptQuota> getReceiptQuota() async {
    if (fail) throw Exception('offline');
    final pending = pendingQuota;
    if (pending != null) return pending.future;
    return quota;
  }
  @override
  Future<void> deleteAccount() async { deleteCalls++; if (deleteFail) throw Exception('offline'); }
  @override
  Future<UserBootstrapResult> bootstrap() => throw UnimplementedError();
  @override
  Future<void> completeOnboarding(String nickname) => throw UnimplementedError();
  @override
  Future<String> getNicknameSuggestion() => throw UnimplementedError();
}

/// 닉네임 저장 결과와 실패를 제어한다.
class _ProfileUsers extends _QuotaUsers implements MemberProfileRepository {
  String? nickname = 'Mellow Otter';
  int reads = 0;
  int writes = 0;
  bool saveFails = false;
  @override
  Future<MemberProfile> getProfile() async { reads++; return MemberProfile(nickname: nickname, quota: quota); }
  @override
  Future<String> updateNickname(String value) async { writes++; if (saveFails) throw Exception('offline'); return nickname = value; }
}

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
  setUp(() {
    final oldAuth = AuthService.instance;
    AuthService.instance = _Auth();
    addTearDown(() => AuthService.instance = oldAuth);
  });

  for (final isMember in [false, true]) {
    testWidgets('프로필 + 버튼으로 추가 시트를 열고 회원에게만 사용량을 표시한다: $isMember', (tester) async {
      final oldUsers = UserRepository.instance;
      UserRepository.instance = _QuotaUsers();
      addTearDown(() => UserRepository.instance = oldUsers);
      await tester.pumpWidget(MaterialApp(home: ProfilePage(isMember: isMember)));
      await tester.tap(find.byKey(const Key('bottom-navigation-add')));
      await tester.pumpAndSettle();
      final sheet = find.byType(HomeAddSheet);
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('· 7 left')), isMember ? findsOneWidget : findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('유지된 프로필 탭 재진입과 추가 메뉴의 포그라운드 복귀에 잔여량을 갱신한다', (tester) async {
    final oldUsers = UserRepository.instance;
    final users = _QuotaUsers();
    UserRepository.instance = users;
    addTearDown(() => UserRepository.instance = oldUsers);
    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: active,
        child: const ProfilePage(isMember: true),
        builder: (_, enabled, child) => TickerMode(enabled: enabled, child: child!),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget);

    active.value = false;
    await tester.pumpAndSettle();
    users.quota = ReceiptQuota(remaining: 6, limit: 10, resetsAt: DateTime.utc(2027));
    active.value = true;
    await tester.pumpAndSettle();
    expect(find.text('6'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    users.quota = ReceiptQuota(remaining: 5, limit: 10, resetsAt: DateTime.utc(2027));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);

    users.quota = ReceiptQuota(remaining: 4, limit: 10, resetsAt: DateTime.utc(2027));
    await tester.tap(find.byKey(const Key('bottom-navigation-add')));
    await tester.pumpAndSettle();
    expect(find.text('· 4 left'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    users.fail = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('· 4 left'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    users.fail = false;
    users.quota = ReceiptQuota(remaining: 3, limit: 10, resetsAt: DateTime.utc(2027));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('· 3 left'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('회원 이름은 한 번 조회하고 수정 성공만 반영한다', (tester) async {
    final old = UserRepository.instance;
    final users = _ProfileUsers();
    UserRepository.instance = users;
    addTearDown(() => UserRepository.instance = old);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
    await tester.pumpAndSettle();
    expect(users.reads, 1);
    final nicknameAction = find.byKey(const Key('profile-nickname-action'));
    await tester.tap(nicknameAction);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  New Name  ');
    users.saveFails = true;
    await tester.tap(nicknameAction);
    await tester.pump();
    expect(find.text('  New Name  '), findsOneWidget);
    expect(users.nickname, 'Mellow Otter');
    users.saveFails = false;
    await tester.tap(nicknameAction);
    await tester.pumpAndSettle();
    expect(find.text('New Name'), findsOneWidget);
    expect(users.writes, 2);
    expect(find.text('7'), findsOneWidget);
  });
  testWidgets('프로필 토스트는 작은 화면에서도 좌우 여백을 유지하고 자동으로 닫힌다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: false)));
    await tester.scrollUntilVisible(find.text('Privacy'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    final toast = find.text('Coming soon');
    expect(toast, findsOneWidget);
    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.margin, const EdgeInsets.symmetric(horizontal: 20, vertical: 12));
    expect(snack.duration, const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(toast, findsNothing);
    expect(tester.takeException(), isNull);
  });
  test('사용자 API의 영수증 잔여량을 읽는다', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/users/me');
      expect(request.headers['authorization'], 'Bearer test-token');
      return http.Response('{"receipt_quota":{"remaining":7,"limit":15,"resets_at":"2026-09-01T00:00:00Z"}}', 200);
    });
    final repository = ApiUserRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'test-token', client: client));
    final quota = await repository.getReceiptQuota();
    expect(quota.remaining, 7);
    expect(quota.limit, 15);
    expect(quota.resetsAt, DateTime.utc(2026, 9, 1));
  });
  test('프로필 조회와 이름 변경은 같은 사용자 API 계약을 사용한다', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'PATCH') {
        expect(request.body, '{"nickname":"New Name"}');
        return http.Response('{"nickname":"New Name"}', 200);
      }
      return http.Response('{"nickname":"Old Name","receipt_quota":{"remaining":7,"limit":15,"resets_at":"2026-09-01T00:00:00Z"}}', 200);
    });
    final repository = ApiUserRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'test-token', client: client));
    final profile = await repository.getProfile();
    expect(profile.nickname, 'Old Name');
    expect(profile.quota.remaining, 7);
    expect(await repository.updateNickname('New Name'), 'New Name');
    expect(requests.map((r) => r.method), ['GET', 'PATCH']);
    expect(requests.every((r) => r.url.path == '/users/me' && r.headers['authorization'] == 'Bearer test-token'), isTrue);
  });
  test('계정 삭제 요청은 인증 토큰을 사용하고 204 응답을 처리한다', () async {
    final client = MockClient((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/users/me');
      expect(request.headers['authorization'], 'Bearer test-token');
      return http.Response('', 204);
    });
    await ApiUserRepository(ApiClient(baseUri: Uri.parse('https://example.com'), accessToken: () => 'test-token', client: client)).deleteAccount();
  });

  for (final size in [const Size(320, 700), const Size(402, 874)]) {
    testWidgets('영수증 사용량의 첫 로딩과 조회 완료 후 카드 크기가 같다 ($size)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final old = UserRepository.instance;
      final pending = Completer<ReceiptQuota>();
      final users = _QuotaUsers()..pendingQuota = pending;
      UserRepository.instance = users;
      addTearDown(() {
        UserRepository.instance = old;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
      final card = find.byKey(const Key('profile-receipt-quota'));
      final placeholderSize = tester.getSize(card);
      expect(tester.widget<Semantics>(card).properties.label, 'Loading receipt scans');
      expect(find.text('Receipt scans left'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      pending.complete(users.quota);
      await tester.pumpAndSettle();
      expect(tester.getSize(card), placeholderSize);
      expect(tester.widget<Semantics>(card).properties.label, isNull);
      expect(find.text('7'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, .7);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('영수증 사용량은 서버 값과 현지 초기화 날짜를 표시하고 실패 시 재시도한다', (tester) async {
    final old = UserRepository.instance;
    final users = _QuotaUsers()..fail = true;
    UserRepository.instance = users;
    addTearDown(() => UserRepository.instance = old);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load receipt scans.'), findsOneWidget);
    users.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    final local = users.quota.resetsAt.toLocal();
    final month = const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][local.month - 1];
    expect(find.text('Resets $month ${local.day} · no rollover'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('/ 10'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, .7);
  });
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
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final old = AuthService.instance;
    AuthService.instance = _Auth();
    addTearDown(() => AuthService.instance = old);
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: true)));
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Enable notifications?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('card_reminders_enabled_user'), isNull);
    await (await SharedPreferences.getInstance()).setBool('card_reminders_enabled_user', true);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    final title = tester.getRect(find.text('Notifications'));
    final action = find.text('Mark all read');
    final actionRect = tester.getRect(action);
    expect(tester.renderObject<RenderParagraph>(action).didExceedMaxLines, isFalse);
    expect(actionRect.right, closeTo(300, .01));
    expect(actionRect.center.dy, closeTo(title.center.dy, .01));
    expect(actionRect.left, greaterThanOrEqualTo(title.right));
    await tester.tap(find.bySemanticsLabel('뒤로 가기'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const MaterialApp(home: ProfilePage(isMember: false)));
    expect(find.byTooltip('Notifications'), findsNothing);
    expect(find.text('15 free AI receipt scans every month'), findsOneWidget);
  });

}
