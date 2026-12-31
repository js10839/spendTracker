// KO: Flutter 시작 시 API·인증·알림 의존성을 구성하고 앱 테마, 라우터와 앱 복귀 처리를 연결한다. | EN: Initializes API, auth, and notification dependencies and wires the app theme, router, and resume handling.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_router.dart';
import 'auth/auth_service.dart';
import 'core/api_client.dart';
import 'data/users/user_repository.dart';
import 'data/payment_methods/payment_method_repository.dart';
import 'data/ledgers/ledger_repository.dart';
import 'calendar/calendar_access.dart';
import 'data/calendar/http_calendar_data_source.dart';
import 'api/api_client.dart' as transport;
import 'data/receipts/receipt_repository.dart';
import 'data/dashboard/dashboard_repository.dart';
import 'notifications/card_reminders.dart';
import 'navigation/swipe_back.dart';

// Flutter 앱의 진입점이다.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const apiUrl = String.fromEnvironment('API_BASE_URL');
  SupabaseClient? authClient;
  if (apiUrl.isNotEmpty) {
    ReceiptRepository.instance = ReceiptRepository(
      transport.ApiClient(
        baseUrl: Uri.parse(apiUrl),
        accessToken: () => authClient?.auth.currentSession?.accessToken,
      ),
    );
  }
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isNotEmpty && key.isNotEmpty) {
    await Supabase.initialize(url: url, publishableKey: key);
    authClient = Supabase.instance.client;
    AuthService.instance = SupabaseAuthService(Supabase.instance.client);
    if (apiUrl.isNotEmpty) {
      final api = ApiClient(
        baseUri: Uri.parse(apiUrl),
        accessToken: () =>
            Supabase.instance.client.auth.currentSession?.accessToken,
      );
      UserRepository.instance = ApiUserRepository(api);
      PaymentMethodRepository.instance = ApiPaymentMethodRepository(api);
      CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api.shared), dataSource: HttpCalendarDataSource(api.shared));
      DashboardRepository.instance = DashboardRepository(api.shared);
    }
  }
  try {
    final reminders = CardReminders.instance;
    reminders.onNotificationTap = openHomeFromCardReminder;
    await reminders.initialize();
  } catch (_) { /* 알림 초기화 실패가 앱 실행을 막지 않게 한다. */ }
  runApp(const SpendingTrackerApp());
}

class SpendingTrackerApp extends StatefulWidget {
  const SpendingTrackerApp({super.key});

  @override
  State<SpendingTrackerApp> createState() => _SpendingTrackerAppState();
}

class _SpendingTrackerAppState extends State<SpendingTrackerApp> with WidgetsBindingObserver {
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); }

  /// 어느 탭에서 복귀해도 기존 카드 알림을 다시 확인한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) CardReminders.instance.sync().catchError((Object _) {});
  }

  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }

  /// 최상단 페이지에 이전 화면이 있을 때 기존 뒤로 가기 처리를 사용한다.
  bool _canSwipeBack() => swipeBackRouteObserver.current is PageRoute && (appRouter.routerDelegate.navigatorKey.currentState?.canPop() ?? false);

  /// 뒤로 가기 차단이나 화면별 결과 반환은 Navigator가 처리한다.
  void _swipeBack() {
    final navigator = appRouter.routerDelegate.navigatorKey.currentState;
    if (_canSwipeBack()) navigator!.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    // 실제 페이지가 정해지기 전까지 기존 첫 화면을 라우터의 홈으로 사용한다.
    return MaterialApp.router(
      title: 'Spending Tracker',
      routerConfig: appRouter,
      // 누르는 순간의 리플과 배경 변화만 끈다.
      theme: ThemeData(splashFactory: NoSplash.splashFactory, highlightColor: Colors.transparent),
      builder: (context, child) => SwipeBack(onBack: _swipeBack, canStart: _canSwipeBack, child: child ?? const SizedBox.shrink()),
    );
  }
}
