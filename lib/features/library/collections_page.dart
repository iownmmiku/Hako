import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';
import '../shared/error_view.dart';
import '../sources/source_install.dart';
import 'library_providers.dart';

void openCollections(BuildContext context) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const CollectionsPage()));
}

Future<int?> editCollection(
  BuildContext context,
  LibraryDao dao,
  List<Collection> collections, {
  Collection? current,
}) async {
  var name = current?.name ?? '';
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void submit() {
          final value = name.trim();
          if (value.isEmpty || value == '默认' || collections.any((c) => c.id != current?.id && c.name == value)) {
            setState(() => error = value.isEmpty ? '请输入名称' : '这个名称已被使用');
            return;
          }
          Navigator.pop(context, value);
        }

        return AlertDialog(
          title: Text(current == null ? '新建收藏夹' : '重命名收藏夹'),
          content: TextFormField(
            autofocus: true,
            initialValue: name,
            decoration: InputDecoration(labelText: '名称', errorText: error),
            onChanged: (value) => name = value,
            onFieldSubmitted: (_) => submit(),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
            FilledButton(onPressed: submit, child: const Text('确定')),
          ],
        );
      },
    ),
  );
  if (result == null) return null;
  if (current == null) return dao.createCollection(result);
  await dao.renameCollection(current.id, result);
  return current.id;
}

class CollectionsPage extends ConsumerWidget {
  const CollectionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dao = ref.watch(libraryDaoProvider);
    final collections = ref.watch(collectionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('管理收藏夹')),
      body: collections.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(error: error),
        data: (rows) => Column(
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('新建收藏夹'),
              onTap: () => editCollection(context, dao, rows),
            ),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('新建后，长按书架上的漫画即可分组'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return ListTile(
                          key: ValueKey<int>(row.id),
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(row.name),
                          onTap: () => editCollection(context, dao, rows, current: row),
                          trailing: PopupMenuButton<String>(
                            tooltip: '管理 ${row.name}',
                            itemBuilder: (_) => <PopupMenuEntry<String>>[
                              const PopupMenuItem(value: 'rename', child: Text('重命名')),
                              if (index > 0) const PopupMenuItem(value: 'up', child: Text('上移')),
                              if (index + 1 < rows.length) const PopupMenuItem(value: 'down', child: Text('下移')),
                              const PopupMenuItem(value: 'delete', child: Text('删除')),
                            ],
                            onSelected: (action) async {
                              if (action == 'rename') {
                                await editCollection(context, dao, rows, current: row);
                              } else if (action == 'delete') {
                                if (await confirm(
                                  context,
                                  title: '删除“${row.name}”？',
                                  message: '漫画会保留在书架上，阅读进度和下载不受影响。',
                                  action: '删除',
                                  destructive: true,
                                )) {
                                  await dao.deleteCollection(row.id);
                                }
                              } else {
                                final ids = rows.map((r) => r.id).toList();
                                ids.removeAt(index);
                                ids.insert(index + (action == 'up' ? -1 : 1), row.id);
                                await dao.reorderCollections(ids);
                              }
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
