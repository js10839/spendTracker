/// 서버가 계산한 현재 영수증 사용 가능 횟수와 초기화 시각이다.
class ReceiptQuota {
  const ReceiptQuota({required this.remaining, required this.limit, required this.resetsAt});
  final int remaining, limit;
  final DateTime resetsAt;
}

/// 프로필 표시와 닉네임 변경에 필요한 회원 정보다.
class MemberProfile {
  const MemberProfile({required this.nickname, required this.quota});
  final String? nickname;
  final ReceiptQuota quota;
}

/// 서버가 반환한 사용자와 가입 정보 입력 필요 여부다.
class UserBootstrapResult {
  const UserBootstrapResult({required this.userId, required this.onboardingRequired});
  final String userId;
  final bool onboardingRequired;
}
