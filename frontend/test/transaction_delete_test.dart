import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/data/transactions/transaction_repository.dart';

void main() {
  test('삭제와 복구는 인증된 가계부 거래 경로를 사용한다', () async {
    final requests = <http.Request>[];
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => 'token', client: MockClient((request) async {
      requests.add(request);
      return http.Response('', 204);
    }));
    addTearDown(api.close);
    final repository = TransactionRepository(api);
    await repository.delete('ledger', 'transaction');
    await repository.undoDelete('ledger', 'transaction');
    expect(requests.map((request) => request.method), ['DELETE', 'POST']);
    expect(requests.map((request) => request.url.path), ['/ledgers/ledger/transactions/transaction', '/ledgers/ledger/transactions/transaction/undo-delete']);
    expect(requests.every((request) => request.headers['authorization'] == 'Bearer token'), isTrue);
  });
}
