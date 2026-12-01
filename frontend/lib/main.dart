import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_router.dart';
import 'auth/auth_service.dart';
import 'core/api_client.dart';
import 'data/users/user_repository.dart';
import 'data/payment_methods/payment_method_repository.dart';
import 'data/ledgers/ledger_repository.dart';
import 'calendar/calendar_access.dart';
import 'calendar/http_calendar_data_source.dart';
import 'dashboard/dashboard_repository.dart';
import 'notifications/card_reminders.dart';

// Flutter 앱의 진입점이다.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isNotEmpty && key.isNotEmpty) {
    await Supabase.initialize(url: url, publishableKey: key);
    AuthService.instance = SupabaseAuthService(Supabase.instance.client);
    const apiUrl = String.fromEnvironment('API_BASE_URL');
    if (apiUrl.isNotEmpty) {
      final api = ApiClient(
        baseUri: Uri.parse(apiUrl),
        accessToken: () => Supabase.instance.client.auth.currentSession?.accessToken,
      );
      UserRepository.instance = ApiUserRepository(api);
      PaymentMethodRepository.instance = ApiPaymentMethodRepository(api);
      CalendarAccess.instance = CalendarAccess(ledgers: LedgerRepository(api.shared), dataSource: HttpCalendarDataSource(api.shared));
      DashboardRepository.instance = DashboardRepository(api.shared);
    }
  }
  try {
    final reminders = CardReminders.instance;
    reminders.onNotificationTap = () => appRouter.goNamed('splash');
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

  @override
  Widget build(BuildContext context) {
    // 실제 페이지가 정해지기 전까지 기존 첫 화면을 라우터의 홈으로 사용한다.
    return MaterialApp.router(
      title: 'Spending Tracker',
      routerConfig: appRouter,
    );
  }
}
