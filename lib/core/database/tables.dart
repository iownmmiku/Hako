import 'dart:convert';

import 'package:drift/drift.dart';

/// `List<String>` 与 JSON 字符串之间的转换，用于标签这类短列表。
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) {
    try {
      final decoded = jsonDecode(fromDb);
      if (decoded is List) {
        return decoded.whereType<String>().toList(growable: false);
      }
    } on FormatException {
      // 数据损坏时当作空列表。
    }
    return const <String>[];
  }

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

/// 本地记录的漫画。`id` 统一用 `<sourceId>/<comicId>`，全局唯一。
///
/// 和 Mihon 一样，读过但没收藏的漫画也存在这里（[favorite] 为 false），
/// 这样它的章节阅读进度、阅读器设置都有地方放；书架只显示 [favorite] 为 true 的。
class LibraryComics extends Table {
  TextColumn get id => text()();
  TextColumn get sourceId => text()();
  TextColumn get comicId => text()();
  TextColumn get title => text()();
  TextColumn get cover => text().nullable()();
  TextColumn get author => text().nullable()();
  TextColumn get description => text().nullable()();

  /// ongoing / completed / hiatus / cancelled / unknown。
  TextColumn get status => text().withDefault(const Constant('unknown'))();
  TextColumn get tags => text().map(const StringListConverter())();

  /// 源自定义的附加字段（JSON）。
  TextColumn get extra => text().nullable()();
  BoolColumn get isNsfw => boolean().withDefault(const Constant(false))();

  /// 在书架里。
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();

  /// 加入书架的时间（没收藏时是第一次记录的时间）。
  DateTimeColumn get dateAdded => dateTime()();

  /// 源上的作品页面，可在浏览器里打开。
  TextColumn get url => text().nullable()();

  /// 章节的主要语言，用于书架上的语言徽标。
  TextColumn get language => text().nullable()();

  /// 这部漫画专用的阅读模式（`ReadingMode.name`），为空时跟随全局设置。
  TextColumn get readingMode => text().nullable()();

  /// 这部漫画专用的屏幕方向（`ReaderOrientation.name`），为空时跟随全局设置。
  TextColumn get orientation => text().nullable()();
  DateTimeColumn get lastReadAt => dateTime().nullable()();
  TextColumn get lastReadChapterId => text().nullable()();
  TextColumn get lastReadChapterName => text().nullable()();
  IntColumn get lastReadPage => integer().withDefault(const Constant(0))();

  /// 最近一次发现新章节的时间。
  DateTimeColumn get lastUpdatedAt => dateTime().nullable()();

  /// 最新一话的发布时间。
  DateTimeColumn get latestChapterAt => dateTime().nullable()();

  /// 最近一次拉取章节列表的时间。
  DateTimeColumn get lastFetchedAt => dateTime().nullable()();
  IntColumn get totalCount => integer().withDefault(const Constant(0))();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  IntColumn get downloadedCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => <Column>{id};
}

/// 漫画的章节。`id` 是 `<sourceId>/<comicId>/<chapterId>`。
class Chapters extends Table {
  TextColumn get id => text()();

  /// 所属漫画在书架表里的 id。
  TextColumn get comicId => text()();
  TextColumn get chapterId => text()();
  TextColumn get name => text()();
  TextColumn get volume => text().nullable()();

  /// 话号，可能带小数（例如 7.5 话）。
  RealColumn get number => real().nullable()();

  /// 源内从第一话开始的顺序号，升序。
  IntColumn get position => integer()();
  TextColumn get scanlator => text().nullable()();
  TextColumn get language => text().nullable()();
  TextColumn get url => text().nullable()();
  IntColumn get pageCount => integer().nullable()();
  DateTimeColumn get publishedAt => dateTime().nullable()();
  /// 读完的时间；为空表示未读。
  DateTimeColumn get readAt => dateTime().nullable()();

  /// 上次读到第几页（从 0 开始），用于“继续阅读”。
  IntColumn get lastPageRead => integer().withDefault(const Constant(0))();

  /// 第一次拉取到这一章的时间。
  DateTimeColumn get fetchedAt => dateTime().nullable()();

  /// 只能在外部站点阅读时的地址。
  TextColumn get externalUrl => text().nullable()();
  BoolColumn get bookmarked => boolean().withDefault(const Constant(false))();

  /// none / downloaded。
  TextColumn get downloadState => text().withDefault(const Constant('none'))();
  TextColumn get extra => text().nullable()();

  @override
  Set<Column> get primaryKey => <Column>{id};
}

/// 收藏夹（对应 Mihon 的分类）。
class Collections extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// 排序方式的名字（`LibrarySort.name`），每个收藏夹各自记忆。
  TextColumn get sortType => text().withDefault(const Constant('dateAdded'))();
  BoolColumn get sortAscending => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
}

class ComicCollections extends Table {
  TextColumn get comicId => text()();
  IntColumn get collectionId => integer()();

  @override
  Set<Column> get primaryKey => <Column>{comicId, collectionId};
}

/// 阅读历史。没加入书架的漫画读过之后也会出现在这里。
class HistoryEntries extends Table {
  TextColumn get comicId => text()();
  TextColumn get sourceId => text()();
  TextColumn get title => text()();
  TextColumn get cover => text().nullable()();
  TextColumn get author => text().nullable()();
  TextColumn get chapterId => text().nullable()();
  TextColumn get chapterName => text().nullable()();
  IntColumn get page => integer().withDefault(const Constant(0))();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get readAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{comicId};
}

/// 下载队列。`id` 是章节 id（`<sourceId>/<comicId>/<chapterId>`）。
class DownloadTasks extends Table {
  TextColumn get id => text()();
  TextColumn get sourceId => text()();

  /// 漫画在本地的 id（`<sourceId>/<comicId>`）。
  TextColumn get comicId => text()();

  /// 入队顺序，越小的越先下载。
  IntColumn get sequence => integer()();
  TextColumn get chapterId => text()();
  TextColumn get chapterName => text()();
  TextColumn get comicTitle => text()();
  TextColumn get cover => text().nullable()();

  /// queued / running / paused / done / failed。
  TextColumn get state => text().withDefault(const Constant('queued'))();
  IntColumn get totalPages => integer().withDefault(const Constant(0))();
  IntColumn get downloadedPages => integer().withDefault(const Constant(0))();
  IntColumn get downloadedBytes => integer().withDefault(const Constant(0))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get error => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{id};
}

/// 追踪条目，例如绑定到 Bangumi 的某部漫画。
class TrackItems extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 本地书架里的漫画 id；还没绑定本地漫画时为空。
  TextColumn get comicId => text().nullable()();

  /// 提供追踪能力的源，例如 bangumi。
  TextColumn get trackerId => text()();
  TextColumn get remoteId => text()();
  TextColumn get remoteTitle => text()();
  TextColumn get remoteCover => text().nullable()();
  TextColumn get remoteUrl => text().nullable()();

  /// 追踪源自己定义的状态编号。
  IntColumn get status => integer().withDefault(const Constant(0))();
  RealColumn get progress => real().withDefault(const Constant(0))();

  /// 远端条目的总话数；不知道时为空。
  IntColumn get remoteTotal => integer().nullable()();
  IntColumn get score => integer().nullable()();
  BoolColumn get autoSync => boolean().withDefault(const Constant(true))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => <Set<Column>>[
    <Column>{comicId, trackerId},
  ];
}

/// 已安装的内容源。
class InstalledSources extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// manifest 里声明的版本号。
  TextColumn get version => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// 入口脚本 main.js 的绝对路径。
  TextColumn get entryPath => text()();

  /// manifest 的原始 JSON，调试和升级时会用到。
  TextColumn get manifest => text()();
  DateTimeColumn get installedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{id};
}

/// 源私有的键值存储：源设置、账号信息、`storage.get/set` 的数据、Cookie 罐都在这里。
/// 每个源只能读写自己 sourceId 下的键。
class SourceKv extends Table {
  TextColumn get sourceId => text()();
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{sourceId, key};
}

/// 漫画详情和章节列表的缓存，供离线查看和追更比对使用。`comicId` 是 `<sourceId>/<comicId>`。
class ComicDetailsCache extends Table {
  TextColumn get comicId => text()();
  TextColumn get data => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{comicId};
}

/// 追更发现的“新章节”，驱动“动态”页的更新流。`chapterId` 是章节 id。
class UpdateEntries extends Table {
  TextColumn get chapterId => text()();
  TextColumn get comicId => text()();
  TextColumn get comicTitle => text()();
  TextColumn get chapterName => text()();
  TextColumn get cover => text().nullable()();
  DateTimeColumn get fetchedAt => dateTime()();
  BoolColumn get seen => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => <Column>{chapterId};
}

/// 搜索历史，最近的在前。
class SearchHistory extends Table {
  TextColumn get query => text()();
  DateTimeColumn get searchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{query};
}
