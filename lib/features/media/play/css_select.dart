import 'package:html/dom.dart';

/// 按 jsoup 的选择器语法查找元素。
///
/// 网页源配置（和 Animeko 的订阅格式兼容）是照着 jsoup 写的，`package:html` 自带的
/// `querySelectorAll` 不认 `:eq()`、`:has()`、`:contains()` 这些写法，`nth-child` 也只支持纯数字，
/// 所以这里自己实现一份。支持：
/// - 类型、`*`、`#id`、`.class`；
/// - 属性 `[a]` `[a=v]` `[a^=v]` `[a$=v]` `[a*=v]` `[a|=v]`，以及 jsoup 的 `[a~=正则]`、`[^前缀]`；
/// - 组合符：空格、`>`、`+`、`~`，逗号分隔多组；
/// - 伪类：`first-child` `last-child` `only-child` `first-of-type` `last-of-type` `only-of-type`
///   `empty` `root` `nth-child()` `nth-last-child()` `nth-of-type()` `nth-last-of-type()`
///   `not()` `is()` `has()` `contains()` `containsOwn()` `matches()` `matchesOwn()`
///   `eq()` `lt()` `gt()`。
///
/// 结果按文档顺序排列、去重；和 jsoup 一样，[root] 本身符合时也算在内。
/// 选择器写错时抛 [FormatException]。
List<Element> cssSelect(Node root, String selector) {
  final groups = _Parser(selector).parse();
  final found = <Element>[];
  void visit(Node node) {
    if (node is Element && groups.any((g) => g.matches(node))) found.add(node);
    for (final child in node.nodes) {
      visit(child);
    }
  }

  visit(root);
  return found;
}

/// 和 jsoup 的 `text()` 一样：包括子元素的文字，空白折叠成一个空格并去掉首尾。
String elementText(Node node) => node.text?.replaceAll(_space, ' ').trim() ?? '';

/// 只算元素自己的文字节点，不含子元素。
String ownText(Element element) => element.nodes
    .whereType<Text>()
    .map((t) => t.data)
    .join()
    .replaceAll(_space, ' ')
    .trim();

final RegExp _space = RegExp(r'\s+');

List<Element> _siblings(Element e) {
  final parent = e.parent;
  return parent == null ? <Element>[e] : parent.children;
}

/// 一组用组合符连起来的复合选择器，从右往左匹配。
class _Complex {
  _Complex(this.parts, this.combinators);

  /// parts[i] 和 parts[i + 1] 之间用 combinators[i] 连接。
  final List<_Compound> parts;
  final List<String> combinators;

  /// 给 `:has()` 用：第一个组合符写在最前面（比如 `> a`），以 [scope] 为起点。
  String? leading;

  bool matches(Element e, [Element? scope]) => _matchFrom(parts.length - 1, e, scope);

  bool _matchFrom(int i, Element e, Element? scope) {
    if (!parts[i].matches(e)) return false;
    if (i == 0) {
      if (scope == null) return true;
      return _relates(leading ?? ' ', e, (candidate) => identical(candidate, scope));
    }
    return _relates(combinators[i - 1], e, (candidate) => _matchFrom(i - 1, candidate, scope));
  }

  static bool _relates(String combinator, Element e, bool Function(Element) test) {
    switch (combinator) {
      case '>':
        final parent = e.parent;
        return parent != null && test(parent);
      case '+':
        final previous = e.previousElementSibling;
        return previous != null && test(previous);
      case '~':
        for (var s = e.previousElementSibling; s != null; s = s.previousElementSibling) {
          if (test(s)) return true;
        }
        return false;
      default:
        for (var p = e.parent; p != null; p = p.parent) {
          if (test(p)) return true;
        }
        return false;
    }
  }
}

class _Compound {
  final List<bool Function(Element)> tests = <bool Function(Element)>[];

  bool matches(Element e) => tests.every((test) => test(e));
}

class _Parser {
  _Parser(this.source);

  final String source;
  int _i = 0;

  FormatException _error(String why) => FormatException('选择器 "$source" 有误：$why', source, _i);

  bool get _done => _i >= source.length;
  String get _peek => source[_i];

  void _skipSpace() {
    while (!_done && _isSpace(_peek)) {
      _i++;
    }
  }

  static bool _isSpace(String c) => c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';

  List<_Complex> parse() {
    final groups = _list(nested: false);
    if (!_done) throw _error('多余的 "${source.substring(_i)}"');
    return groups;
  }

  /// 逗号分隔的一组选择器。[nested] 时遇到右括号停下，并允许以组合符开头（给 `:has()` 用）。
  List<_Complex> _list({required bool nested}) {
    final groups = <_Complex>[];
    while (true) {
      _skipSpace();
      String? leading;
      if (nested && !_done && '>+~'.contains(_peek)) {
        leading = _peek;
        _i++;
        _skipSpace();
      }
      groups.add(_complex()..leading = leading);
      _skipSpace();
      if (_done || (nested && _peek == ')')) break;
      if (_peek != ',') throw _error('这里应该是逗号');
      _i++;
    }
    if (groups.isEmpty) throw _error('是空的');
    return groups;
  }

  _Complex _complex() {
    final parts = <_Compound>[_compound()];
    final combinators = <String>[];
    while (true) {
      final start = _i;
      _skipSpace();
      if (_done || _peek == ',' || _peek == ')') {
        _i = start;
        _skipSpace();
        break;
      }
      var combinator = ' ';
      if ('>+~'.contains(_peek)) {
        combinator = _peek;
        _i++;
        _skipSpace();
      } else if (_i == start) {
        break;
      }
      combinators.add(combinator);
      parts.add(_compound());
    }
    return _Complex(parts, combinators);
  }

  _Compound _compound() {
    final compound = _Compound();
    if (_done) throw _error('意外结束');
    if (_peek == '*') {
      _i++;
    } else if (_isNameChar(_peek)) {
      final tag = _name().toLowerCase();
      compound.tests.add((e) => e.localName?.toLowerCase() == tag);
    }
    var any = compound.tests.isNotEmpty || (_i > 0 && source[_i - 1] == '*');
    while (!_done) {
      final c = _peek;
      if (c == '#') {
        _i++;
        final id = _name();
        compound.tests.add((e) => e.id == id);
      } else if (c == '.') {
        _i++;
        final name = _name();
        compound.tests.add((e) => e.classes.contains(name));
      } else if (c == '[') {
        compound.tests.add(_attribute());
      } else if (c == ':') {
        compound.tests.add(_pseudo());
      } else {
        break;
      }
      any = true;
    }
    if (!any) throw _error('看不懂 "${source.substring(_i)}"');
    return compound;
  }

  static bool _isNameChar(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x80 ||
        (code >= 0x30 && code <= 0x39) ||
        (code >= 0x41 && code <= 0x5a) ||
        (code >= 0x61 && code <= 0x7a) ||
        c == '-' ||
        c == '_' ||
        c == '\\';
  }

  String _name() {
    final buffer = StringBuffer();
    while (!_done && _isNameChar(_peek)) {
      if (_peek == '\\' && _i + 1 < source.length) {
        _i++;
      }
      buffer.write(_peek);
      _i++;
    }
    if (buffer.isEmpty) throw _error('缺少名字');
    return buffer.toString();
  }

  String _value() {
    _skipSpace();
    if (_done) throw _error('属性值没写完');
    final quote = _peek;
    if (quote == '"' || quote == "'") {
      _i++;
      final end = source.indexOf(quote, _i);
      if (end < 0) throw _error('引号没闭合');
      final value = source.substring(_i, end);
      _i = end + 1;
      return value;
    }
    // 和 jsoup 一样按方括号配对读取，这样不加引号的正则里也能写 [ab]。
    final start = _i;
    var depth = 0;
    while (!_done) {
      final c = _peek;
      if (c == '\\') {
        _i += 2;
        continue;
      }
      if (c == '[') depth++;
      if (c == ']') {
        if (depth == 0) break;
        depth--;
      }
      _i++;
    }
    if (_i > source.length) _i = source.length;
    return source.substring(start, _i).trim();
  }

  bool Function(Element) _attribute() {
    _i++; // [
    _skipSpace();
    var prefix = false;
    if (!_done && _peek == '^') {
      prefix = true;
      _i++;
    }
    final name = _name().toLowerCase();
    _skipSpace();
    if (_done) throw _error('属性选择器没闭合');
    if (_peek == ']') {
      _i++;
      if (prefix) return (e) => e.attributes.keys.any((k) => '$k'.toLowerCase().startsWith(name));
      return (e) => e.attributes.containsKey(name);
    }
    if (prefix) throw _error('[^前缀] 不能带值');
    var op = _peek;
    if (op == '=') {
      _i++;
    } else if ('^\$*|~!'.contains(op) && _i + 1 < source.length && source[_i + 1] == '=') {
      _i += 2;
    } else {
      throw _error('不认识的属性运算 "$op"');
    }
    final value = _value();
    _skipSpace();
    if (!_done && (_peek == 'i' || _peek == 'I')) _i++;
    _skipSpace();
    if (_done || _peek != ']') throw _error('属性选择器没闭合');
    _i++;
    final lower = value.toLowerCase();
    if (op == '~') {
      // jsoup 里 [attr~=regex] 是正则匹配，不是 CSS 的“空格分隔的词”。
      final pattern = _regex(value);
      return (e) {
        final v = e.attributes[name];
        return v != null && pattern.hasMatch(v);
      };
    }
    return (e) {
      final raw = e.attributes[name];
      if (raw == null) return op == '!';
      final v = raw.toLowerCase();
      return switch (op) {
        '=' => v == lower,
        '!' => v != lower,
        '^' => lower.isNotEmpty && v.startsWith(lower),
        '\$' => lower.isNotEmpty && v.endsWith(lower),
        '*' => lower.isNotEmpty && v.contains(lower),
        '|' => v == lower || v.startsWith('$lower-'),
        _ => false,
      };
    };
  }

  RegExp _regex(String pattern) {
    try {
      return RegExp(pattern);
    } on FormatException {
      throw _error('正则 "$pattern" 有误');
    }
  }

  /// 读取括号里的原始文字（支持嵌套括号和引号）。
  String _argument() {
    if (_done || _peek != '(') throw _error('缺少括号');
    _i++;
    final start = _i;
    var depth = 1;
    String? quote;
    while (!_done) {
      final c = _peek;
      if (quote != null) {
        if (c == '\\') {
          _i++;
        } else if (c == quote) {
          quote = null;
        }
      } else if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '(') {
        depth++;
      } else if (c == ')') {
        depth--;
        if (depth == 0) break;
      }
      _i++;
    }
    if (_done) throw _error('括号没闭合');
    final text = source.substring(start, _i);
    _i++; // )
    return text;
  }

  static String _unquote(String text) {
    final t = text.trim();
    if (t.length >= 2 && (t[0] == '"' || t[0] == "'") && t[t.length - 1] == t[0]) {
      return t.substring(1, t.length - 1);
    }
    return t;
  }

  bool Function(Element) _pseudo() {
    _i++; // :
    if (!_done && _peek == ':') _i++;
    final name = _name().toLowerCase();
    switch (name) {
      case 'first-child':
        return (e) => e.previousElementSibling == null && e.parent != null;
      case 'last-child':
        return (e) => e.nextElementSibling == null && e.parent != null;
      case 'only-child':
        return (e) => e.parent != null && _siblings(e).length == 1;
      case 'first-of-type':
        return (e) => _ofType(e).first == e;
      case 'last-of-type':
        return (e) => _ofType(e).last == e;
      case 'only-of-type':
        return (e) => _ofType(e).length == 1;
      case 'empty':
        return (e) => e.nodes.every((n) => n is Comment || (n is Text && n.data.isEmpty));
      case 'root':
        return (e) => e.parent == null || e.parent is! Element;
    }
    final argument = _argument();
    switch (name) {
      case 'nth-child':
        final nth = _Nth.parse(argument, _error);
        return (e) => nth.matches(_siblings(e).indexOf(e) + 1);
      case 'nth-last-child':
        final nth = _Nth.parse(argument, _error);
        return (e) {
          final list = _siblings(e);
          return nth.matches(list.length - list.indexOf(e));
        };
      case 'nth-of-type':
        final nth = _Nth.parse(argument, _error);
        return (e) => nth.matches(_ofType(e).indexOf(e) + 1);
      case 'nth-last-of-type':
        final nth = _Nth.parse(argument, _error);
        return (e) {
          final list = _ofType(e);
          return nth.matches(list.length - list.indexOf(e));
        };
      case 'eq' || 'lt' || 'gt':
        final n = int.tryParse(argument.trim());
        if (n == null) throw _error(':$name() 里应该是数字');
        return (e) {
          final index = _siblings(e).indexOf(e);
          return switch (name) {
            'eq' => index == n,
            'lt' => index < n,
            _ => index > n,
          };
        };
      case 'not' || 'is' || 'matches-any' || 'where':
        final inner = _Parser(argument).parse();
        if (name == 'not') return (e) => !inner.any((g) => g.matches(e));
        return (e) => inner.any((g) => g.matches(e));
      case 'has':
        final parser = _Parser(argument);
        final inner = parser._list(nested: true);
        if (!parser._done) throw _error(':has() 里多余的内容');
        return (e) => inner.any((g) => _hasMatch(e, g));
      case 'contains':
        final text = _unquote(argument).toLowerCase();
        return (e) => elementText(e).toLowerCase().contains(text);
      case 'containsown':
        final text = _unquote(argument).toLowerCase();
        return (e) => ownText(e).toLowerCase().contains(text);
      case 'matches':
        final pattern = _regex(_unquote(argument));
        return (e) => pattern.hasMatch(elementText(e));
      case 'matchesown':
        final pattern = _regex(_unquote(argument));
        return (e) => pattern.hasMatch(ownText(e));
    }
    throw _error('不支持 :$name');
  }

  static List<Element> _ofType(Element e) {
    final tag = e.localName;
    return _siblings(e).where((s) => s.localName == tag).toList();
  }

  static bool _hasMatch(Element scope, _Complex selector) {
    bool search(Element node) {
      for (final child in node.children) {
        if (selector.matches(child, scope) || search(child)) return true;
      }
      return false;
    }

    final leading = selector.leading;
    if (leading == '+' || leading == '~') {
      for (var s = scope.nextElementSibling; s != null; s = s.nextElementSibling) {
        if (selector.matches(s, scope) || search(s)) return true;
      }
      return false;
    }
    return search(scope);
  }
}

/// `an+b` 形式的序号表达式。
class _Nth {
  const _Nth(this.a, this.b);

  final int a, b;

  static _Nth parse(String text, FormatException Function(String) error) {
    final t = text.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (t == 'odd') return const _Nth(2, 1);
    if (t == 'even') return const _Nth(2, 0);
    final m = RegExp(r'^([+-]?\d*)n([+-]\d+)?$').firstMatch(t);
    if (m != null) {
      final rawA = m[1]!;
      final a = switch (rawA) {
        '' || '+' => 1,
        '-' => -1,
        _ => int.parse(rawA),
      };
      return _Nth(a, int.tryParse(m[2] ?? '0') ?? 0);
    }
    final b = int.tryParse(t);
    if (b == null) throw error('看不懂序号 "$text"');
    return _Nth(0, b);
  }

  /// [position] 从 1 开始。
  bool matches(int position) {
    if (position < 1) return false;
    if (a == 0) return position == b;
    final n = (position - b) / a;
    return n >= 0 && n == n.truncateToDouble();
  }
}
