import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/auth/login_code_page.dart';
import 'package:spending_tracker/auth/login_email_page.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/models/user_models.dart';
import 'package:spending_tracker/design_system/components.dart';
import 'package:spending_tracker/design_system/tokens.dart';

class FakeUserRepository implements UserRepository {
  @override
  Future<void> completeOnboarding(String nickname) async {}
  @override
  Future<String> getNicknameSuggestion() async => 'Mellow Otter';
  int calls = 0;
  bool shouldFail = false;
  Completer<void>? bootstrapGate;
  bool onboardingRequired = false;
  @override
  Future<UserBootstrapResult> bootstrap() async {
    calls++;
    if (bootstrapGate != null) await bootstrapGate!.future;
    if (shouldFail) throw StateError('unavailable');
    return UserBootstrapResult(userId: 'test-user', onboardingRequired: onboardingRequired);
  }
}

class FakeAuthService implements AuthService {
  @override
  String? get currentEmail => 'user@example.com';
  final Object sessionIdentity = Object();
  @override
  Object get currentSessionIdentity => sessionIdentity;
  @override
  String? get currentUserId => 'test-user';
  @override
  bool get hasCurrentUsableSession => true;
  final sent = <String>[];
  final verified = <String>[];
  bool shouldFail = false;
  Completer<void>? verifyGate;

  @override
  Future<bool> hasUsableSession() async => false;

  @override
  Future<bool> refreshUsableSession() async => false;

  @override
  Future<void> sendCode(String email) async {
    sent.add(email);
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    verified.add('$email:$code');
    if (verifyGate != null) await verifyGate!.future;
    if (shouldFail) throw const InvalidOtpException();
  }
}

void main() {
  testWidgets('이메일 화면은 디자인 간격과 뒤로 가기 대체 경로를 사용한다', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: '/login', routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginEmailPage()),
      GoRoute(path: '/onboarding', name: 'onboarding', builder: (_, _) => const Scaffold(body: Text('Onboarding'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('login-email'));
    final field = tester.widget<TextField>(find.descendant(of: input, matching: find.byType(TextField)));
    final helper = find.text('We’ll send you a confirmation email.');
    expect(tester.getTopLeft(input).dx, 20);
    expect(tester.getTopLeft(helper).dy - tester.getBottomLeft(input).dy, 8);
    expect(field.style!.fontWeight, FontWeight.w600);
    expect(field.decoration!.hintStyle!.fontWeight, FontWeight.w600);
    expect(tester.widget<Text>(find.text('What’s your email')).style!.fontSize, 32);
    expect(tester.widget<AppButton>(find.byType(AppButton)).disabledForegroundColor, AppTokens.textSecondary);
    await tester.tap(find.byType(AppBackButton));
    await tester.pumpAndSettle();
    expect(find.text('Onboarding'), findsOneWidget);
  });

  for (final newUser in [false, true]) {
    testWidgets('인증 후 회원 판별 중에도 스캔하고 ${newUser ? '가입' : '홈'}으로 이동한다', (tester) async {
      final auth = FakeAuthService()..verifyGate = Completer<void>();
      final users = FakeUserRepository()..bootstrapGate = Completer<void>()..onboardingRequired = newUser;
      final oldAuth = AuthService.instance;
      final oldUsers = UserRepository.instance;
      AuthService.instance = auth;
      UserRepository.instance = users;
      addTearDown(() { AuthService.instance = oldAuth; UserRepository.instance = oldUsers; });
      final router = GoRouter(initialLocation: '/code', routes: [
        GoRoute(path: '/', name: 'home', builder: (_, _) => const Scaffold(body: Text('Home'))),
        GoRoute(path: '/signup', name: 'signup', builder: (_, _) => const Scaffold(body: Text('Signup'))),
        GoRoute(path: '/code', builder: (_, _) => const LoginCodePage(email: 'test@example.com')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.enterText(find.byKey(const Key('login-code')), '123456');
      await tester.pump();
      expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isTrue);
      auth.verifyGate!.complete();
      await tester.pump();
      expect(users.calls, 1);
      expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isTrue);
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isTrue);
      users.bootstrapGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(newUser ? 'Signup' : 'Home'), findsOneWidget);
    });
  }

  testWidgets('OTP 확인 중에만 스캔하고 실패하면 바로 중단한다', (tester) async {
    final auth = FakeAuthService()..verifyGate = Completer<void>()..shouldFail = true;
    final oldAuth = AuthService.instance;
    AuthService.instance = auth;
    addTearDown(() => AuthService.instance = oldAuth);
    await tester.pumpWidget(const MaterialApp(home: LoginCodePage(email: 'test@example.com')));
    await tester.enterText(find.byKey(const Key('login-code')), '123456');
    await tester.pump();
    expect(auth.verified, ['test@example.com:123456']);
    expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    final before = tester.getTopLeft(find.byKey(const Key('otp-scan-line'))).dy;
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getTopLeft(find.byKey(const Key('otp-scan-line'))).dy, greaterThan(before));
    auth.verifyGate!.complete();
    await tester.pump();
    expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isFalse);
    expect(find.text("That code doesn't match. Try again."), findsOneWidget);
    expect(tester.widgetList<AppCodeDigit>(find.byType(AppCodeDigit)).every((digit) => digit.state == AppCodeDigitState.invalid), isTrue);
    final initialPosition = tester.getTopLeft(find.byType(AppCodeDigit).first).dx;
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getTopLeft(find.byType(AppCodeDigit).first).dx, isNot(initialPosition));
    await tester.enterText(find.byKey(const Key('login-code')), '12345');
    await tester.pump();
    expect(tester.widgetList<AppCodeDigit>(find.byType(AppCodeDigit)).any((digit) => digit.state == AppCodeDigitState.invalid), isFalse);
    await tester.pump(const Duration(milliseconds: 400));
  });
  testWidgets('동작 줄이기가 켜져 있으면 인증 오류를 흔들림 없이 표시한다', (tester) async {
    final oldAuth = AuthService.instance;
    AuthService.instance = FakeAuthService()..shouldFail = true;
    addTearDown(() => AuthService.instance = oldAuth);
    await tester.pumpWidget(const MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: LoginCodePage(email: 'test@example.com'))));
    await tester.enterText(find.byKey(const Key('login-code')), '123456');
    await tester.pump();
    final position = tester.getTopLeft(find.byType(AppCodeDigit).first);
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getTopLeft(find.byType(AppCodeDigit).first), position);
    expect(tester.widgetList<AppCodeDigit>(find.byType(AppCodeDigit)).every((digit) => digit.state == AppCodeDigitState.invalid), isTrue);
  });

  testWidgets('기존 회원 이메일 발송, 코드 실패와 재전송 후 인증', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = FakeAuthService();
    final previous = AuthService.instance;
    final previousUsers = UserRepository.instance;
    final users = FakeUserRepository();
    UserRepository.instance = users;
    AuthService.instance = auth;
    addTearDown(() => AuthService.instance = previous);
    addTearDown(() => UserRepository.instance = previousUsers);
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/login',
          name: 'login-email',
          builder: (_, _) => const LoginEmailPage(),
        ),
        GoRoute(
          path: '/login/code',
          name: 'login-code',
          builder: (_, state) => LoginCodePage(email: state.extra as String),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.enterText(find.byType(TextField), 'invalid');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(auth.sent, isEmpty);
    await tester.enterText(find.byType(TextField), 'test@example.com');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(auth.sent, ['test@example.com']);
    expect(find.text('Check your inbox'), findsOneWidget);
    auth.shouldFail = true;
    await tester.enterText(find.byKey(const Key('login-code')), '123456');
    await tester.pump();
    await tester.pump();
    expect(
      find.text("That code doesn't match. Try again."),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    await tester.ensureVisible(find.text('Resend code'));
    await tester.tap(find.text('Resend code'));
    await tester.pump();
    expect(auth.sent, ['test@example.com', 'test@example.com']);
    auth.shouldFail = false;
    await tester.enterText(find.byKey(const Key('login-code')), '654321');
    await tester.pumpAndSettle();
    expect(auth.verified, [
      'test@example.com:123456',
      'test@example.com:654321',
    ]);
    expect(find.text('Home'), findsOneWidget);
    expect(users.calls, 1);
  });

  testWidgets('인증 후 초기화 실패 시 코드 검증 없이 재시도한다', (tester) async {
    final auth = FakeAuthService();
    final users = FakeUserRepository()..shouldFail = true;
    final oldAuth = AuthService.instance;
    final oldUsers = UserRepository.instance;
    AuthService.instance = auth;
    UserRepository.instance = users;
    addTearDown(() { AuthService.instance = oldAuth; UserRepository.instance = oldUsers; });
    final router = GoRouter(initialLocation: '/code', routes: [
      GoRoute(path: '/', name: 'home', builder: (_, _) => const Scaffold(body: Text('Home'))),
      GoRoute(path: '/code', builder: (_, _) => const LoginCodePage(email: 'test@example.com')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.enterText(find.byKey(const Key('login-code')), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Unable to set up your account. Please try again.'), findsOneWidget);
    expect(tester.widgetList<AppCodeDigit>(find.byType(AppCodeDigit)).any((digit) => digit.state == AppCodeDigitState.invalid), isFalse);
    expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isFalse);
    users.shouldFail = false;
    users.bootstrapGate = Completer<void>();
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(tester.widget<AppCodeVerificationScan>(find.byType(AppCodeVerificationScan)).verifying, isTrue);
    users.bootstrapGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(auth.verified.length, 1);
    expect(users.calls, 2);
  });
}
