import 'package:material_ui/material_ui.dart';

import '../../source/api/source_spec.dart';

/// 筛选项的当前值：按 [options] 的顺序，每项一个字符串（多选用逗号连接）。
List<String> defaultOptionValues(List<SourceOption> options) =>
    <String>[for (final option in options) option.defaultValue ?? ''];

/// 一排筛选按钮，点开选值。搜索页和分类页共用。
class OptionBar extends StatelessWidget {
  const OptionBar({super.key, required this.options, required this.values, required this.onChanged});

  final List<SourceOption> options;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;

  String _summary(SourceOption option, String value) {
    final selected = value.isEmpty ? const <String>[] : value.split(',');
    final texts = <String>[
      for (final choice in option.choices)
        if (selected.contains(choice.value)) choice.text,
    ];
    if (texts.isEmpty) return option.isMulti ? '不限' : value;
    return texts.join('、');
  }

  Future<void> _pick(BuildContext context, int index) async {
    final option = options[index];
    final current = values[index];
    final String? picked;
    if (option.isMulti) {
      picked = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (context) => _MultiChoiceSheet(option: option, initial: current),
      );
    } else {
      picked = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              if (option.label.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(option.label, style: Theme.of(context).textTheme.titleMedium),
                ),
              for (final choice in option.choices)
                ListTile(
                  title: Text(choice.text),
                  trailing: choice.value == current ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, choice.value),
                ),
            ],
          ),
        ),
      );
    }
    if (picked == null || picked == current) return;
    onChanged(<String>[...values]..[index] = picked);
  }

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = options[index];
          final label = option.label.isEmpty ? '' : '${option.label}：';
          return ActionChip(
            avatar: const Icon(Icons.tune, size: 16),
            label: Text('$label${_summary(option, values[index])}'),
            onPressed: () => _pick(context, index),
          );
        },
      ),
    );
  }
}

class _MultiChoiceSheet extends StatefulWidget {
  const _MultiChoiceSheet({required this.option, required this.initial});

  final SourceOption option;
  final String initial;

  @override
  State<_MultiChoiceSheet> createState() => _MultiChoiceSheetState();
}

class _MultiChoiceSheetState extends State<_MultiChoiceSheet> {
  late final Set<String> _selected = widget.initial.isEmpty ? <String>{} : widget.initial.split(',').toSet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                for (final choice in widget.option.choices)
                  CheckboxListTile(
                    title: Text(choice.text),
                    value: _selected.contains(choice.value),
                    onChanged: (checked) => setState(() {
                      checked == true ? _selected.add(choice.value) : _selected.remove(choice.value);
                    }),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: <Widget>[
                TextButton(onPressed: () => setState(_selected.clear), child: const Text('清空')),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.pop(context, <String>[
                    for (final choice in widget.option.choices)
                      if (_selected.contains(choice.value)) choice.value,
                  ].join(',')),
                  child: const Text('确定'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
