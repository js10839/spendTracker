// KO: API에서 반환하는 접근 가능한 가계부의 ID와 이름을 담는 모델이다. | EN: Represents an accessible ledger's server ID and name.

/// 접근 가능한 가계부의 서버 식별자와 이름이다.
class Ledger {
  const Ledger({required this.id, required this.name});
  final String id;
  final String name;
}
