// KO: 로그인 세션의 영수증 잔여량을 공유하고 최신 서버 응답만 반영한다. | EN: Shares the signed-in session's receipt quota and applies only the latest server response.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../auth/auth_service.dart';
import '../../models/user_models.dart';
import 'user_repository.dart';

/// 프로필과 스캔 흐름이 같은 로그인 세션의 잔여량을 구독한다.
class ReceiptQuotaState extends ChangeNotifier {
  ReceiptQuotaState._(this._auth, this._repository, this._userId)
    : _sessionIdentity = _auth.currentSessionIdentity {
    final auth = _auth;
    if (auth is AuthStateObserver) {
      _authChanges = (auth as AuthStateObserver).authChanges.listen((_) {
        if (!isCurrent) _invalidate();
      });
    }
  }

  static ReceiptQuotaState? _active;

  final AuthService _auth;
  final UserRepository _repository;
  final String _userId;
  final Object? _sessionIdentity;
  StreamSubscription<void>? _authChanges;
  ReceiptQuota? _quota;
  String? _nickname;
  Future<void>? _pending;
  int _requestId = 0;
  bool _attempted = false;
  bool _invalidated = false;

  /// 같은 로그인에서는 하나의 상태를 공유하고 게스트에게는 조회를 열지 않는다.
  static ReceiptQuotaState? get current {
    final previous = _active;
    if (previous?.isCurrent == true) return previous;
    final auth = AuthService.instance;
    final userId = auth.currentUserId;
    _active = userId == null
        ? null
        : ReceiptQuotaState._(auth, UserRepository.instance, userId);
    if (previous != null) scheduleMicrotask(previous._invalidate);
    return _active;
  }

  /// 토큰 갱신은 허용하고 로그아웃이나 새 로그인 이후에는 이전 상태를 숨긴다.
  bool get isCurrent =>
      !_invalidated &&
      identical(_auth, AuthService.instance) &&
      identical(_repository, UserRepository.instance) &&
      _auth.currentUserId == _userId &&
      _auth.currentSessionIdentity == _sessionIdentity;

  ReceiptQuota? get quota => isCurrent ? _quota : null;
  String? get nickname => isCurrent ? _nickname : null;
  bool get isLoading => isCurrent && (!_attempted || _pending != null);

  /// 평소에는 진행 중인 조회를 공유하고 스캔 결과가 도착하면 새 조회를 시작한다.
  Future<void> refresh({bool force = false}) {
    if (!isCurrent) return Future.value();
    final pending = _pending;
    if (!force && pending != null) return pending;

    final requestId = ++_requestId;
    return _pending = Future.microtask(() => _load(requestId));
  }

  /// 프로필 API가 이름과 잔여량을 함께 제공하면 한 요청으로 읽는다.
  Future<void> _load(int requestId) async {
    if (!_canApply(requestId)) return;
    notifyListeners();
    try {
      final repository = _repository;
      if (repository is MemberProfileRepository) {
        final result = await (repository as MemberProfileRepository)
            .getProfile();
        if (!_canApply(requestId)) return;
        _nickname = result.nickname;
        _quota = result.quota;
      } else if (repository is ReceiptQuotaRepository) {
        final result = await (repository as ReceiptQuotaRepository)
            .getReceiptQuota();
        if (_canApply(requestId)) _quota = result;
      }
    } catch (_) {
      // 서버 조회가 실패해도 마지막으로 확인한 값은 다음 조회까지 유지한다.
    } finally {
      if (_canApply(requestId)) {
        _attempted = true;
        _pending = null;
        notifyListeners();
      }
    }
  }

  /// 이전 조회나 인증 세션의 응답이 현재 값을 덮지 않게 한다.
  bool _canApply(int requestId) => isCurrent && requestId == _requestId;

  /// 이전 세션을 보고 있는 화면에도 값이 사라졌음을 전달한다.
  void _invalidate() {
    if (_invalidated) return;
    _invalidated = true;
    _quota = null;
    _nickname = null;
    _pending = null;
    unawaited(_authChanges?.cancel());
    _authChanges = null;
    notifyListeners();
  }
}
