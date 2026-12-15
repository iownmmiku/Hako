/// 一个引用块或普通段落，内部的文字可以有不同样式。
typedef BBCodeBlock = ({bool quoted, List<BBCodeSpan> spans});

class BBCodeSpan {
  const BBCodeSpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.underline = false,
    this.url,
  });

  final String text;
  final bool bold, italic, strike, underline;
  final String? url;
}

final _tag = RegExp(r'\[(/?)([a-zA-Z][\w-]*)(?:=([^\[\]\r\n]*))?\]');
final _emote = RegExp(r'\(bgm\d+\)', caseSensitive: false);
final _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
final _domainWithPort = RegExp(r'^(?:[\w-]+\.)+[\w-]+:\d+(?:[/?#]|$)');
final _userInfo = RegExp(r'^https://[^/?#]*@', caseSensitive: false);
final _invalid = RegExp(r'[\s\\\x00-\x1f\x7f]');

String? _link(String address) {
  var url = address.trim();
  if (url.isEmpty || _invalid.hasMatch(url)) return null;
  if (!_scheme.hasMatch(url) || _domainWithPort.hasMatch(url)) {
    url = url.startsWith('//') ? 'https:$url' : 'https://$url';
  }
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return _userInfo.hasMatch(url) ? null : uri.toString();
}

/// 不解释 HTML。标签错配时整段退回普通文字，不保留任何可点击区域。
List<BBCodeBlock> parseBBCode(String source) {
  final text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final blocks = <BBCodeBlock>[];
  var spans = <BBCodeSpan>[];
  final stack = <String>[];
  String? link;
  int? addressStart;
  var cursor = 0;

  List<BBCodeBlock> plain() {
    final body = text.replaceAll(_tag, '').replaceAll(_emote, '[表情]');
    return <BBCodeBlock>[(quoted: false, spans: <BBCodeSpan>[BBCodeSpan(body)])];
  }

  void flush() {
    if (spans.isEmpty) return;
    blocks.add((quoted: stack.contains('quote'), spans: spans));
    spans = <BBCodeSpan>[];
  }

  void write(String part, {String? url}) {
    if (part.isEmpty) return;
    spans.add(
      BBCodeSpan(
        part.replaceAll(_emote, '[表情]'),
        bold: stack.contains('b'),
        italic: stack.contains('i'),
        strike: stack.contains('s'),
        underline: stack.contains('u'),
        url: url,
      ),
    );
  }

  for (final tag in _tag.allMatches(text)) {
    final name = tag[2]!.toLowerCase();
    final closing = tag[1] == '/';
    final argument = tag[3];
    if (addressStart == null) {
      write(text.substring(cursor, tag.start), url: link);
    } else if (!closing || name != stack.last) {
      return plain();
    }
    cursor = tag.end;

    if (name == 'quote') flush();
    if (!closing) {
      // 限制嵌套深度，避免异常长的输入反复扫描整个栈。
      if (stack.length >= 64) return plain();
      if (name == 'url' || name == 'img') {
        if (name == 'url' && stack.contains('url')) return plain();
        if (name == 'img' || argument == null) {
          addressStart = tag.end;
        } else {
          link = _link(argument);
        }
      }
      stack.add(name);
      continue;
    }

    if (argument != null || stack.isEmpty || stack.removeLast() != name) return plain();
    if (name == 'url' || name == 'img') {
      if (addressStart != null) {
        final address = text.substring(addressStart, tag.start);
        write(name == 'img' ? '[图片]' : address, url: _link(address));
        addressStart = null;
      }
      if (name == 'url') link = null;
    }
  }
  if (stack.isNotEmpty) return plain();
  write(text.substring(cursor));
  flush();
  return blocks;
}
