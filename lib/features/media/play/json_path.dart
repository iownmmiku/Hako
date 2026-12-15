/// 够网页源配置用的一小部分 JSONPath：`$`、`.key`、`['a','b']`、`[*]`、`.*`、`[0]`、`..key`。
///
/// 返回所有命中的值，按出现顺序排列。路径写错时抛 [FormatException]。
List<Object?> jsonPathSelect(Object? root, String path) {
  var current = <Object?>[root];
  final steps = _parse(path.trim());
  for (final step in steps) {
    final next = <Object?>[];
    for (final value in current) {
      step(value, next);
    }
    current = next;
  }
  return current;
}

typedef _Step = void Function(Object? value, List<Object?> out);

List<_Step> _parse(String path) {
  if (!path.startsWith(r'$')) throw FormatException('JSONPath 要以 \$ 开头', path);
  final steps = <_Step>[];
  var i = 1;
  while (i < path.length) {
    final c = path[i];
    if (c == '.') {
      final recursive = i + 1 < path.length && path[i + 1] == '.';
      i += recursive ? 2 : 1;
      final start = i;
      while (i < path.length && path[i] != '.' && path[i] != '[') {
        i++;
      }
      final key = path.substring(start, i);
      if (key.isEmpty && !recursive) throw FormatException('JSONPath 的 . 后面缺少名字', path, i);
      if (recursive) {
        steps.add((value, out) => _descend(value, key.isEmpty ? null : key, out));
      } else {
        steps.add(key == '*' ? _all : _keys(<String>[key]));
      }
    } else if (c == '[') {
      final end = _closing(path, i);
      final inside = path.substring(i + 1, end).trim();
      i = end + 1;
      if (inside == '*') {
        steps.add(_all);
      } else if (RegExp(r'^-?\d+$').hasMatch(inside)) {
        final index = int.parse(inside);
        steps.add((value, out) {
          if (value is List) {
            final at = index < 0 ? value.length + index : index;
            if (at >= 0 && at < value.length) out.add(value[at]);
          }
        });
      } else {
        final keys = <String>[
          for (final part in inside.split(','))
            if (part.trim().isNotEmpty) _unquote(part.trim()),
        ];
        if (keys.isEmpty) throw FormatException('JSONPath 的方括号是空的', path, i);
        steps.add(_keys(keys));
      }
    } else {
      throw FormatException('JSONPath 里看不懂 "$c"', path, i);
    }
  }
  return steps;
}

int _closing(String path, int open) {
  String? quote;
  for (var i = open + 1; i < path.length; i++) {
    final c = path[i];
    if (quote != null) {
      if (c == quote) quote = null;
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == ']') {
      return i;
    }
  }
  throw FormatException('JSONPath 的方括号没闭合', path, open);
}

String _unquote(String text) {
  if (text.length >= 2 && (text[0] == '"' || text[0] == "'") && text[text.length - 1] == text[0]) {
    return text.substring(1, text.length - 1);
  }
  return text;
}

void _all(Object? value, List<Object?> out) {
  if (value is List) out.addAll(value);
  if (value is Map) out.addAll(value.values);
}

_Step _keys(List<String> keys) => (value, out) {
  if (value is! Map) return;
  for (final key in keys) {
    if (value.containsKey(key)) out.add(value[key]);
  }
};

void _descend(Object? value, String? key, List<Object?> out) {
  if (value is Map) {
    if (key != null && value.containsKey(key)) out.add(value[key]);
    if (key == null) out.addAll(value.values);
    for (final child in value.values) {
      _descend(child, key, out);
    }
  } else if (value is List) {
    if (key == null) out.addAll(value);
    for (final child in value) {
      _descend(child, key, out);
    }
  }
}
