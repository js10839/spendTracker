import '../../core/api_client.dart';

/// 서버가 계산한 현재 영수증 사용 가능 횟수와 초기화 시각이다.
class ReceiptQuota {
  const ReceiptQuota({required this.remaining, required this.limit, required this.resetsAt});
  final int remaining, limit;
  final DateTime resetsAt;
}

/// 프로필에서 사용하는 영수증 사용량 조회 계약이다.
abstract class ReceiptQuotaRepository {
  Future<ReceiptQuota> getReceiptQuota();
}

/// 프로필 표시와 닉네임 변경에 필요한 회원 정보다.
class MemberProfile {
  const MemberProfile({required this.nickname, required this.quota});
  final String? nickname;
  final ReceiptQuota quota;
}

/// 회원 프로필 조회와 닉네임 변경 계약이다.
abstract class MemberProfileRepository {
  Future<MemberProfile> getProfile();
  Future<String> updateNickname(String nickname);
}

/// 인증된 사용자 계정 삭제 요청을 화면에서 분리한다.
abstract class AccountDeletionRepository {
  Future<void> deleteAccount();
}

/// 서버가 반환한 사용자와 가입 정보 입력 필요 여부다.
class UserBootstrapResult {
  const UserBootstrapResult({required this.userId, required this.onboardingRequired});
  final String userId;
  final bool onboardingRequired;
}

/// 앱 사용자 초기화를 화면에서 분리한다.
abstract class UserRepository {
  static UserRepository instance = const UnconfiguredUserRepository();

  /// 인증된 사용자의 앱 프로필과 기본 데이터를 초기화한다.
  Future<UserBootstrapResult> bootstrap();

  /// 저장하지 않은 무작위 표시 이름 후보를 조회한다.
  Future<String> getNicknameSuggestion();

  /// 확인한 표시 이름으로 가입 정보 입력을 완료한다.
  Future<void> completeOnboarding(String nickname);
}

/// API 주소가 없는 실행 환경에서 설정 누락을 알린다.
class UnconfiguredUserRepository implements UserRepository {
  const UnconfiguredUserRepository();

  @override
  Future<UserBootstrapResult> bootstrap() async => throw StateError('API is not configured');

  @override
  Future<String> getNicknameSuggestion() async => throw StateError('API is not configured');

  @override
  Future<void> completeOnboarding(String nickname) async => throw StateError('API is not configured');
}

/// FastAPI의 사용자 초기화 API를 호출한다.
class ApiUserRepository implements UserRepository, ReceiptQuotaRepository, AccountDeletionRepository, MemberProfileRepository {
  const ApiUserRepository(this.api);
  final ApiClient api;

  /// 서버에서 계정 삭제를 완료할 때까지 기다린다.
  @override
  Future<void> deleteAccount() async {
    await api.shared.deleteJson(['users', 'me']);
  }

  /// 인증된 사용자의 서버 기준 잔여량을 조회한다.
  @override
  Future<ReceiptQuota> getReceiptQuota() async {
    final body = await api.get('/users/me');
    final quota = body['receipt_quota'];
    if (quota is! Map<String, dynamic> || quota['remaining'] is! int || quota['limit'] is! int || quota['resets_at'] is! String) throw const FormatException('Invalid receipt quota');
    return ReceiptQuota(remaining: quota['remaining'] as int, limit: quota['limit'] as int, resetsAt: DateTime.parse(quota['resets_at'] as String));
  }

  /// 한 번의 요청으로 이름과 영수증 사용량을 함께 읽는다.
  @override
  Future<MemberProfile> getProfile() async {
    final body = await api.get('/users/me');
    final nickname = body['nickname'];
    final quota = body['receipt_quota'];
    if (nickname != null && nickname is! String) throw const FormatException('Invalid nickname');
    if (quota is! Map<String, dynamic> || quota['remaining'] is! int || quota['limit'] is! int || quota['resets_at'] is! String) throw const FormatException('Invalid receipt quota');
    return MemberProfile(nickname: nickname as String?, quota: ReceiptQuota(remaining: quota['remaining'] as int, limit: quota['limit'] as int, resetsAt: DateTime.parse(quota['resets_at'] as String)));
  }

  /// 서버가 저장해 반환한 이름을 사용한다.
  @override
  Future<String> updateNickname(String nickname) async {
    final body = await api.shared.patchJson(['users', 'me'], body: {'nickname': nickname});
    if (body is! Map<String, dynamic> || body['nickname'] is! String || (body['nickname'] as String).trim().isEmpty) throw const FormatException('Invalid nickname');
    return body['nickname'] as String;
  }

  @override
  Future<void> completeOnboarding(String nickname) async {
    await api.post('/users/me/onboarding/complete', body: {'nickname': nickname});
  }

  @override
  Future<String> getNicknameSuggestion() async {
    final body = await api.get('/users/me/nickname-suggestion');
    final nickname = body['nickname'];
    if (nickname is! String || nickname.trim().isEmpty) throw const FormatException('Missing nickname');
    return nickname;
  }

  @override
  Future<UserBootstrapResult> bootstrap() async {
    final body = await api.post('/users/me/bootstrap');
    final userId = body['user_id'];
    if (userId is! String || userId.isEmpty) throw const FormatException('Missing user_id');
    final onboardingRequired = body['onboarding_required'];
    if (onboardingRequired is! bool) throw const FormatException('Missing onboarding_required');
    return UserBootstrapResult(userId: userId, onboardingRequired: onboardingRequired);
  }
}
