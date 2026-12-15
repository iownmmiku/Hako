/// 播放源共用的小工具：取文字的接口、搜索关键词、集号解析。
library;

/// 按地址取回文字。播放源只依赖这个接口，测试里可以换成假的。
abstract interface class TextFetcher {
  Future<String> get(Uri url, {Map<String, String> headers});

  Future<String> post(Uri url, Object body, {Map<String, String> headers});
}

/// 浏览器风格的 UA。网页源配置大多是对着电脑版网页写的，手机版的页面结构可能不一样。
const String desktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/126.0.0.0 Safari/537.36';

final RegExp _punctuation = RegExp(r'''[\s!-/:-@\[-`{-~·！-／：-＠［-｀｛-､、。「」『』【】〈〉《》〔〕～—…・♪☆★♡♥]+''');
final RegExp _cjk = RegExp(r'[぀-ヿ㐀-鿿豈-﫿가-힯]');
final RegExp _latin = RegExp(r'^[A-Za-z0-9]+$');
final RegExp _suffix = RegExp(
  r'^(?:第.+[季期部章篇]|season\d*|s\d+|\d+(?:st|nd|rd|th)|part\d*|ova|oad|movie|剧场版|劇場版|续篇|續篇)$',
  caseSensitive: false,
);

/// 条目名在站点上搜索时用的关键词。
///
/// 站点搜索大多只做子串匹配，而站点给条目起的名字和 Bangumi 的往往只有开头一段相同（季度、副标题的写法各不相同），
/// 所以 [onlyFirstWord] 时只取开头那一段：宁可搜出整个系列，也别带上站点没有的字。
/// - 通常取第一个词（“葬送的芙莉莲 第二季”取“葬送的芙莉莲”）；
/// - 开头单独一个字多半是“新”“续”之类的前缀，跳过它取后面的词，后面没有可取的才用它；
/// - 太短的英文词区分不出条目，连同后面的英文词一起取（“NEW GAME!!”取“NEW GAME”），到季度词为止。
///
/// [removeSpecial] 时先把标点换成空格。
String searchKeyword(String name, {bool removeSpecial = true, bool onlyFirstWord = true}) {
  final cleaned = (removeSpecial ? name.replaceAll(_punctuation, ' ') : name).trim();
  if (!onlyFirstWord) return cleaned.replaceAll(RegExp(r'\s+'), ' ');
  final words = cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  String? prefix;
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    if (prefix != null && (word.length < 2 || _suffix.hasMatch(word))) return prefix;
    if (_latin.hasMatch(word)) {
      if (word.length >= 4) return word;
      final run = <String>[word];
      for (var j = i + 1; j < words.length && _latin.hasMatch(words[j]) && !_suffix.hasMatch(words[j]); j++) {
        run.add(words[j]);
      }
      return run.join(' ');
    }
    if (word.length >= 2) return word;
    prefix = word;
  }
  return prefix ?? cleaned;
}

/// 比较条目名时去掉空格和标点，统一大小写。
String normalizeTitle(String text) => text.replaceAll(_punctuation, '').toLowerCase();

/// 名字里有没有中日韩文字。
bool hasCjk(String text) => _cjk.hasMatch(text);

const Map<String, int> _chineseDigits = <String, int>{
  '〇': 0, '零': 0, '一': 1, '二': 2, '两': 2, '三': 3, '四': 4,
  '五': 5, '六': 6, '七': 7, '八': 8, '九': 9,
};

/// “十二”“二十五”“一百零三”这样的中文数字。认不出时返回 null。
int? parseChineseNumber(String text) {
  if (text.isEmpty) return null;
  var total = 0;
  var current = 0;
  for (final ch in text.split('')) {
    final digit = _chineseDigits[ch];
    if (digit != null) {
      current = digit;
    } else if (ch == '十') {
      total += (current == 0 ? 1 : current) * 10;
      current = 0;
    } else if (ch == '百') {
      total += (current == 0 ? 1 : current) * 100;
      current = 0;
    } else {
      return null;
    }
  }
  return total + current;
}

final RegExp _plainNumber = RegExp(r'^\d+(?:\.\d+)?$');
final RegExp _numberInName = RegExp(r'第\s*([\d.]+|[〇零一二两三四五六七八九十百]+)\s*[话話集期回]|(?:^|[^a-z])ep?\s*(\d+(?:\.\d+)?)', caseSensitive: false);
final RegExp _digits = RegExp(r'\d+(?:\.\d+)?');
final RegExp _movieName = RegExp(r'^(?:正片|高清版?|全集|完整版|剧场版|劇場版|HD|BD|TC|TS)$|(?:2160|1440|1080|720)P|[24]K', caseSensitive: false);
final RegExp _special = RegExp(r'^(?:SP|OVA|OAD|PV|CM|NCOP|NCED|OP|ED|特别篇|特別篇|番外)\s*\d*', caseSensitive: false);

/// 从剧集名或配置取出的集号文字里认出第几集，认不出时返回 null。
///
/// 依次看：纯数字（“01”“12.5”）、“第 X 集/话”、“EP01”、名字里只有一个数字；
/// 只有“正片”“1080P”这类名字的当作电影，算第 1 集。
double? parseEpisodeNumber(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (_plainNumber.hasMatch(text)) return double.parse(text);
  if (_special.hasMatch(text)) return null;
  final chinese = parseChineseNumber(text);
  if (chinese != null) return chinese.toDouble();
  final named = _numberInName.firstMatch(text);
  if (named != null) {
    final value = named[1] ?? named[2]!;
    return double.tryParse(value) ?? parseChineseNumber(value)?.toDouble();
  }
  final numbers = _digits.allMatches(text).toList();
  if (numbers.length == 1 && !_movieName.hasMatch(text)) return double.parse(numbers.first[0]!);
  if (_movieName.hasMatch(text)) return 1;
  return null;
}

/// 集号显示成“3”“12.5”，没有时显示原名。
String episodeLabel(double? number, String name) {
  if (number == null) return name;
  return number == number.truncateToDouble() ? number.toInt().toString() : number.toString();
}
