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
import 'api/api_client.dart' as transport;
import 'data/receipts/receipt_repository.dart';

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
      CalendarAccess.instance = CalendarAccess(
        ledgers: LedgerRepository(api.shared),
        dataSource: HttpCalendarDataSource(api.shared),
      );
    }
  }
  runApp(const SpendingTrackerApp());
}

class SpendingTrackerApp extends StatelessWidget {
  const SpendingTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 실제 페이지가 정해지기 전까지 기존 첫 화면을 라우터의 홈으로 사용한다.
    return MaterialApp.router(
      title: 'Spending Tracker',
      routerConfig: appRouter,
    );
  }
}
