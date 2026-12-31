// KO: 거래 품목의 카테고리 이름을 서버 ID로 바꾸며, 이전 이름과 표시용 별칭도 찾아본다. | EN: Resolves item category labels to server IDs, including legacy names and display aliases.

/// 실제 서버 이름을 먼저 쓰고, 이름이 없을 때만 이전 이름과 표시 별칭을 찾는다.
String? categoryIdForName(Map<String, String> categories, String name) {
  final exactName = name.trim().toLowerCase();
  final exact = categories.entries.where((entry) => entry.value.trim().toLowerCase() == exactName).firstOrNull;
  if (exact != null) return exact.key;
  final key = _categoryKey(name);
  return categories.entries.where((entry) => _categoryKey(entry.value) == key).firstOrNull?.key;
}

/// 예전 이름과 현재의 표시 이름을 같은 카테고리로 비교한다.
String _categoryKey(String name) => switch (name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')) {
  'food' => 'grocery',
  'bills' => 'utilitiesbills',
  final key => key,
};
