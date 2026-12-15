import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'bbcode.dart';
import 'media_data.dart';

class BBCodeText extends ConsumerStatefulWidget {
  const BBCodeText(this.text, {super.key});

  final String text;

  @override
  ConsumerState<BBCodeText> createState() => _BBCodeTextState();
}

class _BBCodeTextState extends ConsumerState<BBCodeText> {
  late List<BBCodeBlock> _blocks;
  final _links = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    _blocks = parseBBCode(widget.text);
  }

  @override
  void didUpdateWidget(BBCodeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) {
      _clearLinks();
      _blocks = parseBBCode(widget.text);
    }
  }

  void _clearLinks() {
    for (final recognizer in _links.values) {
      recognizer.dispose();
    }
    _links.clear();
  }

  @override
  void dispose() {
    _clearLinks();
    super.dispose();
  }

  TextSpan _span(BBCodeSpan part, Color linkColor) {
    final url = part.url;
    final decorations = <TextDecoration>[
      if (part.strike) TextDecoration.lineThrough,
      if (part.underline || url != null) TextDecoration.underline,
    ];
    return TextSpan(
      text: part.text,
      style: TextStyle(
        fontWeight: part.bold ? FontWeight.bold : null,
        fontStyle: part.italic ? FontStyle.italic : null,
        decoration: decorations.isEmpty ? null : TextDecoration.combine(decorations),
        color: url == null ? null : linkColor,
      ),
      recognizer: url == null
          ? null
          : _links.putIfAbsent(
              url,
              () => TapGestureRecognizer()..onTap = () => openSite(context, ref, url, mode: 'community'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final block in _blocks)
          Container(
            margin: block.quoted ? const EdgeInsets.fromLTRB(12, 6, 0, 6) : null,
            padding: block.quoted ? const EdgeInsets.only(left: 12) : null,
            decoration: block.quoted
                ? BoxDecoration(border: Border(left: BorderSide(width: 3, color: colors.outlineVariant)))
                : null,
            child: Text.rich(
              TextSpan(children: <TextSpan>[for (final part in block.spans) _span(part, colors.primary)]),
              style: TextStyle(height: 1.55, color: block.quoted ? colors.onSurfaceVariant : null),
            ),
          ),
      ],
    );
  }
}
