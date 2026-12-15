import 'package:material_ui/material_ui.dart';

import '../../core/database/app_db.dart';

/// 选择要放进哪些收藏夹。取消返回 null。
Future<Set<int>?> pickCollections(BuildContext context, List<Collection> collections, {Set<int> initial = const <int>{}}) {
  return showDialog<Set<int>>(
    context: context,
    builder: (context) => _CollectionPicker(collections: collections, initial: initial),
  );
}

class _CollectionPicker extends StatefulWidget {
  const _CollectionPicker({required this.collections, required this.initial});

  final List<Collection> collections;
  final Set<int> initial;

  @override
  State<_CollectionPicker> createState() => _CollectionPickerState();
}

class _CollectionPickerState extends State<_CollectionPicker> {
  late final Set<int> _selected = <int>{...widget.initial};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('放入收藏夹'),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final collection in widget.collections)
              CheckboxListTile(
                title: Text(collection.name),
                value: _selected.contains(collection.id),
                onChanged: (checked) => setState(() {
                  checked == true ? _selected.add(collection.id) : _selected.remove(collection.id);
                }),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, _selected), child: const Text('确定')),
      ],
    );
  }
}
