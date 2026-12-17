import 'package:lpinyin/lpinyin.dart';

// Build the reverse map once instead of scanning the whole dictionary per character.
final _simplified = <String, String>{...ChineseHelper.chineseMap, '線': '线', '缐': '线', '綫': '线'};
final _traditional = <String, String>{
  for (final e in ChineseHelper.chineseMap.entries.toList().reversed) e.value: e.key,
  '线': '線',
  '缐': '線',
  '阅': '閱',
  '读': '讀',
  '离': '離',
  '书': '書',
  '画': '畫',
  '台': '臺',
  '发': '發',
};
String convertScript(String value, {bool traditional = false}) {
  final dictionary = traditional ? _traditional : _simplified;
  final out = StringBuffer();
  for (int i = 0; i < value.length; i++) {
    out.write(dictionary[value[i]] ?? value[i]);
  }
  return out.toString();
}

final _punctuation = RegExp(r'[\s·・:：，,。!！?？《》\-]+');
String foldedTitle(String text) => convertScript(text.toLowerCase()).replaceAll(_punctuation, '');

class TitleIndex {
  TitleIndex(Iterable<String> names) : titles = names.map(foldedTitle).where((v) => v.isNotEmpty).toSet().toList();
  final List<String> titles;
  late final List<String> latin = [
    for (final name in titles)
      if (RegExp(r'[\u3400-\u9fff]').hasMatch(name)) ...[
        PinyinHelper.getPinyinE(name, separator: '').toLowerCase(),
        PinyinHelper.getShortPinyin(name).toLowerCase(),
      ],
  ];
  int rank(String folded) {
    if (folded.isEmpty) return 0;
    if (titles.contains(folded)) return 0;
    if (titles.any((v) => v.startsWith(folded))) return 1;
    if (titles.any((v) => v.contains(folded))) return 2;
    if (folded.length >= 2 && RegExp(r'^[a-z0-9]+$').hasMatch(folded)) {
      if (latin.contains(folded)) return 3;
      if (latin.any((v) => v.startsWith(folded))) return 4;
      if (folded.length >= 3 && latin.any((v) => v.contains(folded))) return 5;
    }
    return 99;
  }
}

bool matchesTitle(String name, String query) => query.isEmpty || TitleIndex([name]).rank(foldedTitle(query)) < 99;
