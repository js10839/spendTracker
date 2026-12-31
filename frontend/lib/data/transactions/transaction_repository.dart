// KO: 가계부 거래의 수동 등록, 메모·품목 수정, 검색, 삭제와 복구를 API로 처리한다. | EN: Calls ledger endpoints for manual transaction entry, edits, memo updates, search, deletion, and restoration.

import '../../api/api_client.dart';
import '../../core/date_only.dart';
import '../../models/manual_transaction.dart';
import '../../models/transaction_search.dart';

/// 가계부 거래의 서버 저장을 담당한다.
class TransactionRepository {
  const TransactionRepository(this.api);
  final ApiClient api;

  /// 수동 입력의 품목·세금·팁을 결제 한 건으로 저장한다.
  Future<void> createManual(
    String ledgerId,
    ManualTransaction transaction,
  ) async {
    final result = await api.postJson([
      'ledgers',
      ledgerId,
      'transactions',
    ], body: transaction.toJson());
    if (result is! Map<String, dynamic> || result['id'] is! String) {
      throw const FormatException('Invalid manual transaction response');
    }
  }

  /// 거래와 최종 품목 목록을 수정하고 서버에서 같은 거래를 반환했는지 확인한다.
  Future<void> update(String ledgerId, String transactionId, ManualTransaction transaction) async {
    final result = await api.putJson([
      'ledgers', ledgerId, 'transactions', transactionId,
    ], body: transaction.toJson());
    if (result is! Map<String, dynamic> || result['id'] != transactionId) {
      throw const FormatException('Invalid transaction update response');
    }
  }

  /// 가계부 거래를 삭제한다.
  Future<void> delete(String ledgerId, String transactionId) async {
    await api.deleteJson(['ledgers', ledgerId, 'transactions', transactionId]);
  }

  /// 삭제된 가계부 거래를 복구한다.
  Future<void> undoDelete(String ledgerId, String transactionId) async {
    await api.postJson([
      'ledgers',
      ledgerId,
      'transactions',
      transactionId,
      'undo-delete',
    ]);
  }

  /// 지정된 서버 기간과 결제수단의 품목을 검색한다.
  Future<TransactionSearchResult> search(
    String ledgerId,
    DateTime start,
    DateTime end,
    String query,
    String? paymentMethodId,
  ) async {
    final result = await api.getJson(
      ['ledgers', ledgerId, 'transactions', 'search'],
      queryParameters: {
        'start_date': calendarDateKey(start),
        'end_date': calendarDateKey(end),
        'query': query,
        'payment_method_id': ?paymentMethodId,
      },
    );
    if (result is! Map<String, dynamic>) {
      throw const FormatException('Invalid transaction search response');
    }
    return TransactionSearchResult.fromJson(result);
  }

  /// 거래의 메모만 저장하고 다른 거래 필드는 변경하지 않는다.
  Future<void> updateMemo(
    String ledgerId,
    String transactionId,
    String text,
  ) async {
    final result = await api.patchJson(
      ['ledgers', ledgerId, 'transactions', transactionId, 'memo'],
      body: {'memo': text},
    );
    if (result is! Map<String, dynamic> ||
        result['id'] != transactionId ||
        (result['memo'] != null && result['memo'] is! String)) {
      throw const FormatException('Invalid transaction memo response');
    }
  }
}
