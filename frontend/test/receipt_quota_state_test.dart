import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/data/users/receipt_quota_state.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/models/user_models.dart';

/// 토큰 갱신과 로그아웃, 다른 계정으로의 전환을 구분한다.
class _Auth extends UnconfiguredAuthService implements AuthStateObserver {
  final changes = StreamController<void>.broadcast(sync: true);
  @override
  String? currentUserId = 'first';
  @override
  Object? currentSessionIdentity = Object();
  @override
  Stream<void> get authChanges => changes.stream;

  void changeAccount(String? userId) {
    currentUserId = userId;
    currentSessionIdentity = userId == null ? null : Object();
    changes.add(null);
  }
}

/// 각 조회를 따로 완료해 응답의 도착 순서를 제어한다.
class _Users extends UnconfiguredUserRepository
    implements ReceiptQuotaRepository {
  final requests = <Completer<ReceiptQuota>>[];

  @override
  Future<ReceiptQuota> getReceiptQuota() {
    final request = Completer<ReceiptQuota>();
    requests.add(request);
    return request.future;
  }
}

ReceiptQuota _quota(int remaining) =>
    ReceiptQuota(remaining: remaining, limit: 15, resetsAt: DateTime.utc(2027));

void main() {
  late _Auth auth;
  late _Users users;

  setUp(() {
    final oldAuth = AuthService.instance;
    final oldUsers = UserRepository.instance;
    auth = _Auth();
    users = _Users();
    AuthService.instance = auth;
    UserRepository.instance = users;
    addTearDown(() async {
      AuthService.instance = oldAuth;
      UserRepository.instance = oldUsers;
      await auth.changes.close();
    });
  });

  test('파싱 후 조회를 따로 보내고 늦은 응답과 조회 실패가 최신 값을 덮지 않는다', () async {
    final state = ReceiptQuotaState.current!;
    final beforeScan = state.refresh();
    expect(state.refresh(), same(beforeScan));
    await Future<void>.delayed(Duration.zero);
    final afterScan = state.refresh(force: true);
    await Future<void>.delayed(Duration.zero);
    expect(users.requests, hasLength(2));
    users.requests[1].complete(_quota(14));
    await afterScan;
    users.requests[0].complete(_quota(15));
    await beforeScan;
    expect(state.quota?.remaining, 14);

    final failed = state.refresh();
    await Future<void>.delayed(Duration.zero);
    users.requests.last.completeError(StateError('offline'));
    await failed;
    expect(state.quota?.remaining, 14);
    final retry = state.refresh();
    await Future<void>.delayed(Duration.zero);
    users.requests.last.complete(_quota(13));
    await retry;
    expect(state.quota?.remaining, 13);
  });

  test('토큰 갱신은 값을 유지하고 로그아웃 전 응답은 새 계정에 표시하지 않는다', () async {
    final first = ReceiptQuotaState.current!;
    final loaded = first.refresh();
    await Future<void>.delayed(Duration.zero);
    users.requests.single.complete(_quota(14));
    await loaded;
    auth.changes.add(null);
    expect(ReceiptQuotaState.current, same(first));
    expect(first.quota?.remaining, 14);

    final lateResponse = first.refresh();
    await Future<void>.delayed(Duration.zero);
    auth.changeAccount(null);
    expect(ReceiptQuotaState.current, isNull);
    expect(first.quota, isNull);

    auth.changeAccount('second');
    final second = ReceiptQuotaState.current!;
    expect(second, isNot(same(first)));
    expect(second.quota, isNull);
    final newAccount = second.refresh();
    await Future<void>.delayed(Duration.zero);
    users.requests[2].complete(_quota(10));
    await newAccount;
    users.requests[1].complete(_quota(13));
    await lateResponse;
    expect(first.quota, isNull);
    expect(second.quota?.remaining, 10);
  });
}
