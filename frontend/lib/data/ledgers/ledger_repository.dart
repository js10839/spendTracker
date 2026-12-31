// KO: 현재 회원이 접근할 수 있는 가계부를 서버에서 조회하고 Ledger 모델로 변환한다. | EN: Fetches the ledgers accessible to the signed-in user and decodes them as Ledger models.

import '../../api/api_client.dart';
import '../../models/ledger.dart';

/// 현재 사용자가 접근 가능한 가계부를 조회한다.
class LedgerRepository {
  const LedgerRepository(this.api);
  final ApiClient api;

  /// 인증된 가계부 목록을 서버 응답 그대로 읽는다.
  Future<List<Ledger>> list() async {
    final json = await api.getJson(['ledgers']);
    if (json is! List) throw const FormatException('Expected a ledger list');
    return json.map((item) {
      if (item is! Map<String, dynamic> || item['id'] is! String || (item['id'] as String).isEmpty || item['name'] is! String) throw const FormatException('Invalid ledger');
      return Ledger(id: item['id'] as String, name: item['name'] as String);
    }).toList(growable: false);
  }
}
