import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import '../../app/providers.dart';
import '../../core/database/app_db.dart';
import '../../core/database/daos/library_dao.dart';

/// 书架上的全部漫画。
final StreamProvider<List<LibraryItem>> libraryItemsProvider = StreamProvider<List<LibraryItem>>(
  (ref) => ref.watch(libraryDaoProvider).watchLibrary(),
);

/// 已收藏漫画的本地 id，探索和搜索页用它把已收藏的压暗。
final Provider<Set<String>> favoriteKeysProvider = Provider<Set<String>>((ref) {
  final items = ref.watch(libraryItemsProvider).value ?? const <LibraryItem>[];
  return <String>{for (final item in items) item.comic.id};
});

final StreamProvider<List<Collection>> collectionsProvider = StreamProvider<List<Collection>>(
  (ref) => ref.watch(libraryDaoProvider).watchCollections(),
);

/// 本地记录的一部漫画（不一定在书架上）。
final StreamProviderFamily<LibraryComic?, String> libraryComicProvider = StreamProvider.family<LibraryComic?, String>(
  (ref, key) => ref.watch(libraryDaoProvider).watchComic(key),
);

/// 本地记录的章节，按源给出的顺序。
final StreamProviderFamily<List<Chapter>, String> chaptersProvider = StreamProvider.family<List<Chapter>, String>(
  (ref, key) => ref.watch(libraryDaoProvider).watchChapters(key),
);
