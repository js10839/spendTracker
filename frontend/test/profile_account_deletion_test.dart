import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/profile/profile_page.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/design_system/components.dart' show AppDestructiveWarningBadge;
import 'package:spending_tracker/models/user_models.dart';

/// 사용량 응답과 일시적인 조회 실패를 제어한다.
class _QuotaUsers implements UserRepository, ReceiptQuotaRepository, AccountDeletionRepository {
  bool fail = false;
  bool deleteFail = false;
  int deleteCalls = 0;
  Completer<void>? pendingDelete;
  ReceiptQuota quota = ReceiptQuota(remaining: 7, limit: 10, resetsAt: DateTime.utc(2026, 9, 1));
  @override
  Future<ReceiptQuota> getReceiptQuota() async { if (fail) throw Exception('offline'); return quota; }
  @override
  Future<void> deleteAccount() async { deleteCalls++; if (pendingDelete != null) await pendingDelete!.future; if (deleteFail) throw Exception('offline'); }
  @override
  Future<UserBootstrapResult> bootstrap() => throw UnimplementedError();
  @override
  Future<void> completeOnboarding(String nickname) => throw UnimplementedError();
  @override
  Future<String> getNicknameSuggestion() => throw UnimplementedError();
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
  testWidgets('계정 삭제 실패 후 재시도에 성공하면 로그아웃하고 온보딩으로 이동한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const notifications = MethodChannel('dexterous.com/flutter/local_notifications');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(notifications, (call) async => call.method == 'initialize' ? true : null);
    final oldAuth = AuthService.instance;
    final oldUsers = UserRepository.instance;
    final auth = _Auth();
    final users = _QuotaUsers()..deleteFail = true;
    AuthService.instance = auth;
    UserRepository.instance = users;
    final router = GoRouter(initialLocation: '/', routes: [GoRoute(path: '/', builder: (_, _) => const ProfilePage(isMember: true)), GoRoute(path: '/onboarding', builder: (_, _) => const Scaffold(body: Text('Onboarding')))]);
    addTearDown(() { AuthService.instance = oldAuth; UserRepository.instance = oldUsers; router.dispose(); TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(notifications, null); });
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.scrollUntilVisible(find.text('Delete account'), 200, scrollable: find.byType(Scrollable).first);
    // 사용량 카드의 로딩과 이동한 스크롤 위치가 화면에 반영된 뒤 누른다.
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget);
    expect(tester.getSize(find.byType(AppDestructiveWarningBadge)), const Size.square(56));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    users.pendingDelete = Completer<void>();
    await tester.tap(find.text('Yes, delete everything'));
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(find.text('Delete your account?'), findsOneWidget);
    users.pendingDelete!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Unable to delete your account. Please try again.'), findsOneWidget);
    expect(auth.calls, 0);
    users.deleteFail = false;
    await tester.tap(find.text('Yes, delete everything'));
    await tester.pumpAndSettle();
    expect(users.deleteCalls, 2);
    expect(auth.calls, 1);
    expect(find.text('Onboarding'), findsOneWidget);
  });
}
