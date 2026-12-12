// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_db.dart';

// ignore_for_file: type=lint
class $LibraryComicsTable extends LibraryComics
    with TableInfo<$LibraryComicsTable, LibraryComic> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LibraryComicsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unknown'),
  );
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> tags =
      GeneratedColumn<String>(
        'tags',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($LibraryComicsTable.$convertertags);
  static const VerificationMeta _extraMeta = const VerificationMeta('extra');
  @override
  late final GeneratedColumn<String> extra = GeneratedColumn<String>(
    'extra',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isNsfwMeta = const VerificationMeta('isNsfw');
  @override
  late final GeneratedColumn<bool> isNsfw = GeneratedColumn<bool>(
    'is_nsfw',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_nsfw" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dateAddedMeta = const VerificationMeta(
    'dateAdded',
  );
  @override
  late final GeneratedColumn<DateTime> dateAdded = GeneratedColumn<DateTime>(
    'date_added',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readingModeMeta = const VerificationMeta(
    'readingMode',
  );
  @override
  late final GeneratedColumn<String> readingMode = GeneratedColumn<String>(
    'reading_mode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orientationMeta = const VerificationMeta(
    'orientation',
  );
  @override
  late final GeneratedColumn<String> orientation = GeneratedColumn<String>(
    'orientation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReadAtMeta = const VerificationMeta(
    'lastReadAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastReadAt = GeneratedColumn<DateTime>(
    'last_read_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReadChapterIdMeta = const VerificationMeta(
    'lastReadChapterId',
  );
  @override
  late final GeneratedColumn<String> lastReadChapterId =
      GeneratedColumn<String>(
        'last_read_chapter_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastReadChapterNameMeta =
      const VerificationMeta('lastReadChapterName');
  @override
  late final GeneratedColumn<String> lastReadChapterName =
      GeneratedColumn<String>(
        'last_read_chapter_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastReadPageMeta = const VerificationMeta(
    'lastReadPage',
  );
  @override
  late final GeneratedColumn<int> lastReadPage = GeneratedColumn<int>(
    'last_read_page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastUpdatedAtMeta = const VerificationMeta(
    'lastUpdatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastUpdatedAt =
      GeneratedColumn<DateTime>(
        'last_updated_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _latestChapterAtMeta = const VerificationMeta(
    'latestChapterAt',
  );
  @override
  late final GeneratedColumn<DateTime> latestChapterAt =
      GeneratedColumn<DateTime>(
        'latest_chapter_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastFetchedAtMeta = const VerificationMeta(
    'lastFetchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastFetchedAt =
      GeneratedColumn<DateTime>(
        'last_fetched_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _totalCountMeta = const VerificationMeta(
    'totalCount',
  );
  @override
  late final GeneratedColumn<int> totalCount = GeneratedColumn<int>(
    'total_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _unreadCountMeta = const VerificationMeta(
    'unreadCount',
  );
  @override
  late final GeneratedColumn<int> unreadCount = GeneratedColumn<int>(
    'unread_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _downloadedCountMeta = const VerificationMeta(
    'downloadedCount',
  );
  @override
  late final GeneratedColumn<int> downloadedCount = GeneratedColumn<int>(
    'downloaded_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sourceId,
    comicId,
    title,
    cover,
    author,
    description,
    status,
    tags,
    extra,
    isNsfw,
    favorite,
    dateAdded,
    url,
    language,
    readingMode,
    orientation,
    lastReadAt,
    lastReadChapterId,
    lastReadChapterName,
    lastReadPage,
    lastUpdatedAt,
    latestChapterAt,
    lastFetchedAt,
    totalCount,
    unreadCount,
    downloadedCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'library_comics';
  @override
  VerificationContext validateIntegrity(
    Insertable<LibraryComic> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('extra')) {
      context.handle(
        _extraMeta,
        extra.isAcceptableOrUnknown(data['extra']!, _extraMeta),
      );
    }
    if (data.containsKey('is_nsfw')) {
      context.handle(
        _isNsfwMeta,
        isNsfw.isAcceptableOrUnknown(data['is_nsfw']!, _isNsfwMeta),
      );
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    }
    if (data.containsKey('date_added')) {
      context.handle(
        _dateAddedMeta,
        dateAdded.isAcceptableOrUnknown(data['date_added']!, _dateAddedMeta),
      );
    } else if (isInserting) {
      context.missing(_dateAddedMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    }
    if (data.containsKey('reading_mode')) {
      context.handle(
        _readingModeMeta,
        readingMode.isAcceptableOrUnknown(
          data['reading_mode']!,
          _readingModeMeta,
        ),
      );
    }
    if (data.containsKey('orientation')) {
      context.handle(
        _orientationMeta,
        orientation.isAcceptableOrUnknown(
          data['orientation']!,
          _orientationMeta,
        ),
      );
    }
    if (data.containsKey('last_read_at')) {
      context.handle(
        _lastReadAtMeta,
        lastReadAt.isAcceptableOrUnknown(
          data['last_read_at']!,
          _lastReadAtMeta,
        ),
      );
    }
    if (data.containsKey('last_read_chapter_id')) {
      context.handle(
        _lastReadChapterIdMeta,
        lastReadChapterId.isAcceptableOrUnknown(
          data['last_read_chapter_id']!,
          _lastReadChapterIdMeta,
        ),
      );
    }
    if (data.containsKey('last_read_chapter_name')) {
      context.handle(
        _lastReadChapterNameMeta,
        lastReadChapterName.isAcceptableOrUnknown(
          data['last_read_chapter_name']!,
          _lastReadChapterNameMeta,
        ),
      );
    }
    if (data.containsKey('last_read_page')) {
      context.handle(
        _lastReadPageMeta,
        lastReadPage.isAcceptableOrUnknown(
          data['last_read_page']!,
          _lastReadPageMeta,
        ),
      );
    }
    if (data.containsKey('last_updated_at')) {
      context.handle(
        _lastUpdatedAtMeta,
        lastUpdatedAt.isAcceptableOrUnknown(
          data['last_updated_at']!,
          _lastUpdatedAtMeta,
        ),
      );
    }
    if (data.containsKey('latest_chapter_at')) {
      context.handle(
        _latestChapterAtMeta,
        latestChapterAt.isAcceptableOrUnknown(
          data['latest_chapter_at']!,
          _latestChapterAtMeta,
        ),
      );
    }
    if (data.containsKey('last_fetched_at')) {
      context.handle(
        _lastFetchedAtMeta,
        lastFetchedAt.isAcceptableOrUnknown(
          data['last_fetched_at']!,
          _lastFetchedAtMeta,
        ),
      );
    }
    if (data.containsKey('total_count')) {
      context.handle(
        _totalCountMeta,
        totalCount.isAcceptableOrUnknown(data['total_count']!, _totalCountMeta),
      );
    }
    if (data.containsKey('unread_count')) {
      context.handle(
        _unreadCountMeta,
        unreadCount.isAcceptableOrUnknown(
          data['unread_count']!,
          _unreadCountMeta,
        ),
      );
    }
    if (data.containsKey('downloaded_count')) {
      context.handle(
        _downloadedCountMeta,
        downloadedCount.isAcceptableOrUnknown(
          data['downloaded_count']!,
          _downloadedCountMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LibraryComic map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LibraryComic(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      ),
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      tags: $LibraryComicsTable.$convertertags.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}tags'],
        )!,
      ),
      extra: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extra'],
      ),
      isNsfw: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_nsfw'],
      )!,
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
      dateAdded: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}date_added'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      ),
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      ),
      readingMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading_mode'],
      ),
      orientation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}orientation'],
      ),
      lastReadAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_read_at'],
      ),
      lastReadChapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_read_chapter_id'],
      ),
      lastReadChapterName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_read_chapter_name'],
      ),
      lastReadPage: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_read_page'],
      )!,
      lastUpdatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_updated_at'],
      ),
      latestChapterAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}latest_chapter_at'],
      ),
      lastFetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_fetched_at'],
      ),
      totalCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_count'],
      )!,
      unreadCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unread_count'],
      )!,
      downloadedCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}downloaded_count'],
      )!,
    );
  }

  @override
  $LibraryComicsTable createAlias(String alias) {
    return $LibraryComicsTable(attachedDatabase, alias);
  }

  static TypeConverter<List<String>, String> $convertertags =
      const StringListConverter();
}

class LibraryComic extends DataClass implements Insertable<LibraryComic> {
  final String id;
  final String sourceId;
  final String comicId;
  final String title;
  final String? cover;
  final String? author;
  final String? description;

  /// ongoing / completed / hiatus / cancelled / unknown。
  final String status;
  final List<String> tags;

  /// 源自定义的附加字段（JSON）。
  final String? extra;
  final bool isNsfw;

  /// 在书架里。
  final bool favorite;

  /// 加入书架的时间（没收藏时是第一次记录的时间）。
  final DateTime dateAdded;

  /// 源上的作品页面，可在浏览器里打开。
  final String? url;

  /// 章节的主要语言，用于书架上的语言徽标。
  final String? language;

  /// 这部漫画专用的阅读模式（`ReadingMode.name`），为空时跟随全局设置。
  final String? readingMode;

  /// 这部漫画专用的屏幕方向（`ReaderOrientation.name`），为空时跟随全局设置。
  final String? orientation;
  final DateTime? lastReadAt;
  final String? lastReadChapterId;
  final String? lastReadChapterName;
  final int lastReadPage;

  /// 最近一次发现新章节的时间。
  final DateTime? lastUpdatedAt;

  /// 最新一话的发布时间。
  final DateTime? latestChapterAt;

  /// 最近一次拉取章节列表的时间。
  final DateTime? lastFetchedAt;
  final int totalCount;
  final int unreadCount;
  final int downloadedCount;
  const LibraryComic({
    required this.id,
    required this.sourceId,
    required this.comicId,
    required this.title,
    this.cover,
    this.author,
    this.description,
    required this.status,
    required this.tags,
    this.extra,
    required this.isNsfw,
    required this.favorite,
    required this.dateAdded,
    this.url,
    this.language,
    this.readingMode,
    this.orientation,
    this.lastReadAt,
    this.lastReadChapterId,
    this.lastReadChapterName,
    required this.lastReadPage,
    this.lastUpdatedAt,
    this.latestChapterAt,
    this.lastFetchedAt,
    required this.totalCount,
    required this.unreadCount,
    required this.downloadedCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['source_id'] = Variable<String>(sourceId);
    map['comic_id'] = Variable<String>(comicId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['status'] = Variable<String>(status);
    {
      map['tags'] = Variable<String>(
        $LibraryComicsTable.$convertertags.toSql(tags),
      );
    }
    if (!nullToAbsent || extra != null) {
      map['extra'] = Variable<String>(extra);
    }
    map['is_nsfw'] = Variable<bool>(isNsfw);
    map['favorite'] = Variable<bool>(favorite);
    map['date_added'] = Variable<DateTime>(dateAdded);
    if (!nullToAbsent || url != null) {
      map['url'] = Variable<String>(url);
    }
    if (!nullToAbsent || language != null) {
      map['language'] = Variable<String>(language);
    }
    if (!nullToAbsent || readingMode != null) {
      map['reading_mode'] = Variable<String>(readingMode);
    }
    if (!nullToAbsent || orientation != null) {
      map['orientation'] = Variable<String>(orientation);
    }
    if (!nullToAbsent || lastReadAt != null) {
      map['last_read_at'] = Variable<DateTime>(lastReadAt);
    }
    if (!nullToAbsent || lastReadChapterId != null) {
      map['last_read_chapter_id'] = Variable<String>(lastReadChapterId);
    }
    if (!nullToAbsent || lastReadChapterName != null) {
      map['last_read_chapter_name'] = Variable<String>(lastReadChapterName);
    }
    map['last_read_page'] = Variable<int>(lastReadPage);
    if (!nullToAbsent || lastUpdatedAt != null) {
      map['last_updated_at'] = Variable<DateTime>(lastUpdatedAt);
    }
    if (!nullToAbsent || latestChapterAt != null) {
      map['latest_chapter_at'] = Variable<DateTime>(latestChapterAt);
    }
    if (!nullToAbsent || lastFetchedAt != null) {
      map['last_fetched_at'] = Variable<DateTime>(lastFetchedAt);
    }
    map['total_count'] = Variable<int>(totalCount);
    map['unread_count'] = Variable<int>(unreadCount);
    map['downloaded_count'] = Variable<int>(downloadedCount);
    return map;
  }

  LibraryComicsCompanion toCompanion(bool nullToAbsent) {
    return LibraryComicsCompanion(
      id: Value(id),
      sourceId: Value(sourceId),
      comicId: Value(comicId),
      title: Value(title),
      cover: cover == null && nullToAbsent
          ? const Value.absent()
          : Value(cover),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      status: Value(status),
      tags: Value(tags),
      extra: extra == null && nullToAbsent
          ? const Value.absent()
          : Value(extra),
      isNsfw: Value(isNsfw),
      favorite: Value(favorite),
      dateAdded: Value(dateAdded),
      url: url == null && nullToAbsent ? const Value.absent() : Value(url),
      language: language == null && nullToAbsent
          ? const Value.absent()
          : Value(language),
      readingMode: readingMode == null && nullToAbsent
          ? const Value.absent()
          : Value(readingMode),
      orientation: orientation == null && nullToAbsent
          ? const Value.absent()
          : Value(orientation),
      lastReadAt: lastReadAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReadAt),
      lastReadChapterId: lastReadChapterId == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReadChapterId),
      lastReadChapterName: lastReadChapterName == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReadChapterName),
      lastReadPage: Value(lastReadPage),
      lastUpdatedAt: lastUpdatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastUpdatedAt),
      latestChapterAt: latestChapterAt == null && nullToAbsent
          ? const Value.absent()
          : Value(latestChapterAt),
      lastFetchedAt: lastFetchedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastFetchedAt),
      totalCount: Value(totalCount),
      unreadCount: Value(unreadCount),
      downloadedCount: Value(downloadedCount),
    );
  }

  factory LibraryComic.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LibraryComic(
      id: serializer.fromJson<String>(json['id']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      comicId: serializer.fromJson<String>(json['comicId']),
      title: serializer.fromJson<String>(json['title']),
      cover: serializer.fromJson<String?>(json['cover']),
      author: serializer.fromJson<String?>(json['author']),
      description: serializer.fromJson<String?>(json['description']),
      status: serializer.fromJson<String>(json['status']),
      tags: serializer.fromJson<List<String>>(json['tags']),
      extra: serializer.fromJson<String?>(json['extra']),
      isNsfw: serializer.fromJson<bool>(json['isNsfw']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      dateAdded: serializer.fromJson<DateTime>(json['dateAdded']),
      url: serializer.fromJson<String?>(json['url']),
      language: serializer.fromJson<String?>(json['language']),
      readingMode: serializer.fromJson<String?>(json['readingMode']),
      orientation: serializer.fromJson<String?>(json['orientation']),
      lastReadAt: serializer.fromJson<DateTime?>(json['lastReadAt']),
      lastReadChapterId: serializer.fromJson<String?>(
        json['lastReadChapterId'],
      ),
      lastReadChapterName: serializer.fromJson<String?>(
        json['lastReadChapterName'],
      ),
      lastReadPage: serializer.fromJson<int>(json['lastReadPage']),
      lastUpdatedAt: serializer.fromJson<DateTime?>(json['lastUpdatedAt']),
      latestChapterAt: serializer.fromJson<DateTime?>(json['latestChapterAt']),
      lastFetchedAt: serializer.fromJson<DateTime?>(json['lastFetchedAt']),
      totalCount: serializer.fromJson<int>(json['totalCount']),
      unreadCount: serializer.fromJson<int>(json['unreadCount']),
      downloadedCount: serializer.fromJson<int>(json['downloadedCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sourceId': serializer.toJson<String>(sourceId),
      'comicId': serializer.toJson<String>(comicId),
      'title': serializer.toJson<String>(title),
      'cover': serializer.toJson<String?>(cover),
      'author': serializer.toJson<String?>(author),
      'description': serializer.toJson<String?>(description),
      'status': serializer.toJson<String>(status),
      'tags': serializer.toJson<List<String>>(tags),
      'extra': serializer.toJson<String?>(extra),
      'isNsfw': serializer.toJson<bool>(isNsfw),
      'favorite': serializer.toJson<bool>(favorite),
      'dateAdded': serializer.toJson<DateTime>(dateAdded),
      'url': serializer.toJson<String?>(url),
      'language': serializer.toJson<String?>(language),
      'readingMode': serializer.toJson<String?>(readingMode),
      'orientation': serializer.toJson<String?>(orientation),
      'lastReadAt': serializer.toJson<DateTime?>(lastReadAt),
      'lastReadChapterId': serializer.toJson<String?>(lastReadChapterId),
      'lastReadChapterName': serializer.toJson<String?>(lastReadChapterName),
      'lastReadPage': serializer.toJson<int>(lastReadPage),
      'lastUpdatedAt': serializer.toJson<DateTime?>(lastUpdatedAt),
      'latestChapterAt': serializer.toJson<DateTime?>(latestChapterAt),
      'lastFetchedAt': serializer.toJson<DateTime?>(lastFetchedAt),
      'totalCount': serializer.toJson<int>(totalCount),
      'unreadCount': serializer.toJson<int>(unreadCount),
      'downloadedCount': serializer.toJson<int>(downloadedCount),
    };
  }

  LibraryComic copyWith({
    String? id,
    String? sourceId,
    String? comicId,
    String? title,
    Value<String?> cover = const Value.absent(),
    Value<String?> author = const Value.absent(),
    Value<String?> description = const Value.absent(),
    String? status,
    List<String>? tags,
    Value<String?> extra = const Value.absent(),
    bool? isNsfw,
    bool? favorite,
    DateTime? dateAdded,
    Value<String?> url = const Value.absent(),
    Value<String?> language = const Value.absent(),
    Value<String?> readingMode = const Value.absent(),
    Value<String?> orientation = const Value.absent(),
    Value<DateTime?> lastReadAt = const Value.absent(),
    Value<String?> lastReadChapterId = const Value.absent(),
    Value<String?> lastReadChapterName = const Value.absent(),
    int? lastReadPage,
    Value<DateTime?> lastUpdatedAt = const Value.absent(),
    Value<DateTime?> latestChapterAt = const Value.absent(),
    Value<DateTime?> lastFetchedAt = const Value.absent(),
    int? totalCount,
    int? unreadCount,
    int? downloadedCount,
  }) => LibraryComic(
    id: id ?? this.id,
    sourceId: sourceId ?? this.sourceId,
    comicId: comicId ?? this.comicId,
    title: title ?? this.title,
    cover: cover.present ? cover.value : this.cover,
    author: author.present ? author.value : this.author,
    description: description.present ? description.value : this.description,
    status: status ?? this.status,
    tags: tags ?? this.tags,
    extra: extra.present ? extra.value : this.extra,
    isNsfw: isNsfw ?? this.isNsfw,
    favorite: favorite ?? this.favorite,
    dateAdded: dateAdded ?? this.dateAdded,
    url: url.present ? url.value : this.url,
    language: language.present ? language.value : this.language,
    readingMode: readingMode.present ? readingMode.value : this.readingMode,
    orientation: orientation.present ? orientation.value : this.orientation,
    lastReadAt: lastReadAt.present ? lastReadAt.value : this.lastReadAt,
    lastReadChapterId: lastReadChapterId.present
        ? lastReadChapterId.value
        : this.lastReadChapterId,
    lastReadChapterName: lastReadChapterName.present
        ? lastReadChapterName.value
        : this.lastReadChapterName,
    lastReadPage: lastReadPage ?? this.lastReadPage,
    lastUpdatedAt: lastUpdatedAt.present
        ? lastUpdatedAt.value
        : this.lastUpdatedAt,
    latestChapterAt: latestChapterAt.present
        ? latestChapterAt.value
        : this.latestChapterAt,
    lastFetchedAt: lastFetchedAt.present
        ? lastFetchedAt.value
        : this.lastFetchedAt,
    totalCount: totalCount ?? this.totalCount,
    unreadCount: unreadCount ?? this.unreadCount,
    downloadedCount: downloadedCount ?? this.downloadedCount,
  );
  LibraryComic copyWithCompanion(LibraryComicsCompanion data) {
    return LibraryComic(
      id: data.id.present ? data.id.value : this.id,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      title: data.title.present ? data.title.value : this.title,
      cover: data.cover.present ? data.cover.value : this.cover,
      author: data.author.present ? data.author.value : this.author,
      description: data.description.present
          ? data.description.value
          : this.description,
      status: data.status.present ? data.status.value : this.status,
      tags: data.tags.present ? data.tags.value : this.tags,
      extra: data.extra.present ? data.extra.value : this.extra,
      isNsfw: data.isNsfw.present ? data.isNsfw.value : this.isNsfw,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      dateAdded: data.dateAdded.present ? data.dateAdded.value : this.dateAdded,
      url: data.url.present ? data.url.value : this.url,
      language: data.language.present ? data.language.value : this.language,
      readingMode: data.readingMode.present
          ? data.readingMode.value
          : this.readingMode,
      orientation: data.orientation.present
          ? data.orientation.value
          : this.orientation,
      lastReadAt: data.lastReadAt.present
          ? data.lastReadAt.value
          : this.lastReadAt,
      lastReadChapterId: data.lastReadChapterId.present
          ? data.lastReadChapterId.value
          : this.lastReadChapterId,
      lastReadChapterName: data.lastReadChapterName.present
          ? data.lastReadChapterName.value
          : this.lastReadChapterName,
      lastReadPage: data.lastReadPage.present
          ? data.lastReadPage.value
          : this.lastReadPage,
      lastUpdatedAt: data.lastUpdatedAt.present
          ? data.lastUpdatedAt.value
          : this.lastUpdatedAt,
      latestChapterAt: data.latestChapterAt.present
          ? data.latestChapterAt.value
          : this.latestChapterAt,
      lastFetchedAt: data.lastFetchedAt.present
          ? data.lastFetchedAt.value
          : this.lastFetchedAt,
      totalCount: data.totalCount.present
          ? data.totalCount.value
          : this.totalCount,
      unreadCount: data.unreadCount.present
          ? data.unreadCount.value
          : this.unreadCount,
      downloadedCount: data.downloadedCount.present
          ? data.downloadedCount.value
          : this.downloadedCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LibraryComic(')
          ..write('id: $id, ')
          ..write('sourceId: $sourceId, ')
          ..write('comicId: $comicId, ')
          ..write('title: $title, ')
          ..write('cover: $cover, ')
          ..write('author: $author, ')
          ..write('description: $description, ')
          ..write('status: $status, ')
          ..write('tags: $tags, ')
          ..write('extra: $extra, ')
          ..write('isNsfw: $isNsfw, ')
          ..write('favorite: $favorite, ')
          ..write('dateAdded: $dateAdded, ')
          ..write('url: $url, ')
          ..write('language: $language, ')
          ..write('readingMode: $readingMode, ')
          ..write('orientation: $orientation, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('lastReadChapterId: $lastReadChapterId, ')
          ..write('lastReadChapterName: $lastReadChapterName, ')
          ..write('lastReadPage: $lastReadPage, ')
          ..write('lastUpdatedAt: $lastUpdatedAt, ')
          ..write('latestChapterAt: $latestChapterAt, ')
          ..write('lastFetchedAt: $lastFetchedAt, ')
          ..write('totalCount: $totalCount, ')
          ..write('unreadCount: $unreadCount, ')
          ..write('downloadedCount: $downloadedCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    sourceId,
    comicId,
    title,
    cover,
    author,
    description,
    status,
    tags,
    extra,
    isNsfw,
    favorite,
    dateAdded,
    url,
    language,
    readingMode,
    orientation,
    lastReadAt,
    lastReadChapterId,
    lastReadChapterName,
    lastReadPage,
    lastUpdatedAt,
    latestChapterAt,
    lastFetchedAt,
    totalCount,
    unreadCount,
    downloadedCount,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LibraryComic &&
          other.id == this.id &&
          other.sourceId == this.sourceId &&
          other.comicId == this.comicId &&
          other.title == this.title &&
          other.cover == this.cover &&
          other.author == this.author &&
          other.description == this.description &&
          other.status == this.status &&
          other.tags == this.tags &&
          other.extra == this.extra &&
          other.isNsfw == this.isNsfw &&
          other.favorite == this.favorite &&
          other.dateAdded == this.dateAdded &&
          other.url == this.url &&
          other.language == this.language &&
          other.readingMode == this.readingMode &&
          other.orientation == this.orientation &&
          other.lastReadAt == this.lastReadAt &&
          other.lastReadChapterId == this.lastReadChapterId &&
          other.lastReadChapterName == this.lastReadChapterName &&
          other.lastReadPage == this.lastReadPage &&
          other.lastUpdatedAt == this.lastUpdatedAt &&
          other.latestChapterAt == this.latestChapterAt &&
          other.lastFetchedAt == this.lastFetchedAt &&
          other.totalCount == this.totalCount &&
          other.unreadCount == this.unreadCount &&
          other.downloadedCount == this.downloadedCount);
}

class LibraryComicsCompanion extends UpdateCompanion<LibraryComic> {
  final Value<String> id;
  final Value<String> sourceId;
  final Value<String> comicId;
  final Value<String> title;
  final Value<String?> cover;
  final Value<String?> author;
  final Value<String?> description;
  final Value<String> status;
  final Value<List<String>> tags;
  final Value<String?> extra;
  final Value<bool> isNsfw;
  final Value<bool> favorite;
  final Value<DateTime> dateAdded;
  final Value<String?> url;
  final Value<String?> language;
  final Value<String?> readingMode;
  final Value<String?> orientation;
  final Value<DateTime?> lastReadAt;
  final Value<String?> lastReadChapterId;
  final Value<String?> lastReadChapterName;
  final Value<int> lastReadPage;
  final Value<DateTime?> lastUpdatedAt;
  final Value<DateTime?> latestChapterAt;
  final Value<DateTime?> lastFetchedAt;
  final Value<int> totalCount;
  final Value<int> unreadCount;
  final Value<int> downloadedCount;
  final Value<int> rowid;
  const LibraryComicsCompanion({
    this.id = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.comicId = const Value.absent(),
    this.title = const Value.absent(),
    this.cover = const Value.absent(),
    this.author = const Value.absent(),
    this.description = const Value.absent(),
    this.status = const Value.absent(),
    this.tags = const Value.absent(),
    this.extra = const Value.absent(),
    this.isNsfw = const Value.absent(),
    this.favorite = const Value.absent(),
    this.dateAdded = const Value.absent(),
    this.url = const Value.absent(),
    this.language = const Value.absent(),
    this.readingMode = const Value.absent(),
    this.orientation = const Value.absent(),
    this.lastReadAt = const Value.absent(),
    this.lastReadChapterId = const Value.absent(),
    this.lastReadChapterName = const Value.absent(),
    this.lastReadPage = const Value.absent(),
    this.lastUpdatedAt = const Value.absent(),
    this.latestChapterAt = const Value.absent(),
    this.lastFetchedAt = const Value.absent(),
    this.totalCount = const Value.absent(),
    this.unreadCount = const Value.absent(),
    this.downloadedCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LibraryComicsCompanion.insert({
    required String id,
    required String sourceId,
    required String comicId,
    required String title,
    this.cover = const Value.absent(),
    this.author = const Value.absent(),
    this.description = const Value.absent(),
    this.status = const Value.absent(),
    required List<String> tags,
    this.extra = const Value.absent(),
    this.isNsfw = const Value.absent(),
    this.favorite = const Value.absent(),
    required DateTime dateAdded,
    this.url = const Value.absent(),
    this.language = const Value.absent(),
    this.readingMode = const Value.absent(),
    this.orientation = const Value.absent(),
    this.lastReadAt = const Value.absent(),
    this.lastReadChapterId = const Value.absent(),
    this.lastReadChapterName = const Value.absent(),
    this.lastReadPage = const Value.absent(),
    this.lastUpdatedAt = const Value.absent(),
    this.latestChapterAt = const Value.absent(),
    this.lastFetchedAt = const Value.absent(),
    this.totalCount = const Value.absent(),
    this.unreadCount = const Value.absent(),
    this.downloadedCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sourceId = Value(sourceId),
       comicId = Value(comicId),
       title = Value(title),
       tags = Value(tags),
       dateAdded = Value(dateAdded);
  static Insertable<LibraryComic> custom({
    Expression<String>? id,
    Expression<String>? sourceId,
    Expression<String>? comicId,
    Expression<String>? title,
    Expression<String>? cover,
    Expression<String>? author,
    Expression<String>? description,
    Expression<String>? status,
    Expression<String>? tags,
    Expression<String>? extra,
    Expression<bool>? isNsfw,
    Expression<bool>? favorite,
    Expression<DateTime>? dateAdded,
    Expression<String>? url,
    Expression<String>? language,
    Expression<String>? readingMode,
    Expression<String>? orientation,
    Expression<DateTime>? lastReadAt,
    Expression<String>? lastReadChapterId,
    Expression<String>? lastReadChapterName,
    Expression<int>? lastReadPage,
    Expression<DateTime>? lastUpdatedAt,
    Expression<DateTime>? latestChapterAt,
    Expression<DateTime>? lastFetchedAt,
    Expression<int>? totalCount,
    Expression<int>? unreadCount,
    Expression<int>? downloadedCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sourceId != null) 'source_id': sourceId,
      if (comicId != null) 'comic_id': comicId,
      if (title != null) 'title': title,
      if (cover != null) 'cover': cover,
      if (author != null) 'author': author,
      if (description != null) 'description': description,
      if (status != null) 'status': status,
      if (tags != null) 'tags': tags,
      if (extra != null) 'extra': extra,
      if (isNsfw != null) 'is_nsfw': isNsfw,
      if (favorite != null) 'favorite': favorite,
      if (dateAdded != null) 'date_added': dateAdded,
      if (url != null) 'url': url,
      if (language != null) 'language': language,
      if (readingMode != null) 'reading_mode': readingMode,
      if (orientation != null) 'orientation': orientation,
      if (lastReadAt != null) 'last_read_at': lastReadAt,
      if (lastReadChapterId != null) 'last_read_chapter_id': lastReadChapterId,
      if (lastReadChapterName != null)
        'last_read_chapter_name': lastReadChapterName,
      if (lastReadPage != null) 'last_read_page': lastReadPage,
      if (lastUpdatedAt != null) 'last_updated_at': lastUpdatedAt,
      if (latestChapterAt != null) 'latest_chapter_at': latestChapterAt,
      if (lastFetchedAt != null) 'last_fetched_at': lastFetchedAt,
      if (totalCount != null) 'total_count': totalCount,
      if (unreadCount != null) 'unread_count': unreadCount,
      if (downloadedCount != null) 'downloaded_count': downloadedCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LibraryComicsCompanion copyWith({
    Value<String>? id,
    Value<String>? sourceId,
    Value<String>? comicId,
    Value<String>? title,
    Value<String?>? cover,
    Value<String?>? author,
    Value<String?>? description,
    Value<String>? status,
    Value<List<String>>? tags,
    Value<String?>? extra,
    Value<bool>? isNsfw,
    Value<bool>? favorite,
    Value<DateTime>? dateAdded,
    Value<String?>? url,
    Value<String?>? language,
    Value<String?>? readingMode,
    Value<String?>? orientation,
    Value<DateTime?>? lastReadAt,
    Value<String?>? lastReadChapterId,
    Value<String?>? lastReadChapterName,
    Value<int>? lastReadPage,
    Value<DateTime?>? lastUpdatedAt,
    Value<DateTime?>? latestChapterAt,
    Value<DateTime?>? lastFetchedAt,
    Value<int>? totalCount,
    Value<int>? unreadCount,
    Value<int>? downloadedCount,
    Value<int>? rowid,
  }) {
    return LibraryComicsCompanion(
      id: id ?? this.id,
      sourceId: sourceId ?? this.sourceId,
      comicId: comicId ?? this.comicId,
      title: title ?? this.title,
      cover: cover ?? this.cover,
      author: author ?? this.author,
      description: description ?? this.description,
      status: status ?? this.status,
      tags: tags ?? this.tags,
      extra: extra ?? this.extra,
      isNsfw: isNsfw ?? this.isNsfw,
      favorite: favorite ?? this.favorite,
      dateAdded: dateAdded ?? this.dateAdded,
      url: url ?? this.url,
      language: language ?? this.language,
      readingMode: readingMode ?? this.readingMode,
      orientation: orientation ?? this.orientation,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      lastReadChapterId: lastReadChapterId ?? this.lastReadChapterId,
      lastReadChapterName: lastReadChapterName ?? this.lastReadChapterName,
      lastReadPage: lastReadPage ?? this.lastReadPage,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      latestChapterAt: latestChapterAt ?? this.latestChapterAt,
      lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
      totalCount: totalCount ?? this.totalCount,
      unreadCount: unreadCount ?? this.unreadCount,
      downloadedCount: downloadedCount ?? this.downloadedCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(
        $LibraryComicsTable.$convertertags.toSql(tags.value),
      );
    }
    if (extra.present) {
      map['extra'] = Variable<String>(extra.value);
    }
    if (isNsfw.present) {
      map['is_nsfw'] = Variable<bool>(isNsfw.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (dateAdded.present) {
      map['date_added'] = Variable<DateTime>(dateAdded.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (readingMode.present) {
      map['reading_mode'] = Variable<String>(readingMode.value);
    }
    if (orientation.present) {
      map['orientation'] = Variable<String>(orientation.value);
    }
    if (lastReadAt.present) {
      map['last_read_at'] = Variable<DateTime>(lastReadAt.value);
    }
    if (lastReadChapterId.present) {
      map['last_read_chapter_id'] = Variable<String>(lastReadChapterId.value);
    }
    if (lastReadChapterName.present) {
      map['last_read_chapter_name'] = Variable<String>(
        lastReadChapterName.value,
      );
    }
    if (lastReadPage.present) {
      map['last_read_page'] = Variable<int>(lastReadPage.value);
    }
    if (lastUpdatedAt.present) {
      map['last_updated_at'] = Variable<DateTime>(lastUpdatedAt.value);
    }
    if (latestChapterAt.present) {
      map['latest_chapter_at'] = Variable<DateTime>(latestChapterAt.value);
    }
    if (lastFetchedAt.present) {
      map['last_fetched_at'] = Variable<DateTime>(lastFetchedAt.value);
    }
    if (totalCount.present) {
      map['total_count'] = Variable<int>(totalCount.value);
    }
    if (unreadCount.present) {
      map['unread_count'] = Variable<int>(unreadCount.value);
    }
    if (downloadedCount.present) {
      map['downloaded_count'] = Variable<int>(downloadedCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LibraryComicsCompanion(')
          ..write('id: $id, ')
          ..write('sourceId: $sourceId, ')
          ..write('comicId: $comicId, ')
          ..write('title: $title, ')
          ..write('cover: $cover, ')
          ..write('author: $author, ')
          ..write('description: $description, ')
          ..write('status: $status, ')
          ..write('tags: $tags, ')
          ..write('extra: $extra, ')
          ..write('isNsfw: $isNsfw, ')
          ..write('favorite: $favorite, ')
          ..write('dateAdded: $dateAdded, ')
          ..write('url: $url, ')
          ..write('language: $language, ')
          ..write('readingMode: $readingMode, ')
          ..write('orientation: $orientation, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('lastReadChapterId: $lastReadChapterId, ')
          ..write('lastReadChapterName: $lastReadChapterName, ')
          ..write('lastReadPage: $lastReadPage, ')
          ..write('lastUpdatedAt: $lastUpdatedAt, ')
          ..write('latestChapterAt: $latestChapterAt, ')
          ..write('lastFetchedAt: $lastFetchedAt, ')
          ..write('totalCount: $totalCount, ')
          ..write('unreadCount: $unreadCount, ')
          ..write('downloadedCount: $downloadedCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChaptersTable extends Chapters with TableInfo<$ChaptersTable, Chapter> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChaptersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<String> chapterId = GeneratedColumn<String>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _volumeMeta = const VerificationMeta('volume');
  @override
  late final GeneratedColumn<String> volume = GeneratedColumn<String>(
    'volume',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _numberMeta = const VerificationMeta('number');
  @override
  late final GeneratedColumn<double> number = GeneratedColumn<double>(
    'number',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scanlatorMeta = const VerificationMeta(
    'scanlator',
  );
  @override
  late final GeneratedColumn<String> scanlator = GeneratedColumn<String>(
    'scanlator',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pageCountMeta = const VerificationMeta(
    'pageCount',
  );
  @override
  late final GeneratedColumn<int> pageCount = GeneratedColumn<int>(
    'page_count',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _publishedAtMeta = const VerificationMeta(
    'publishedAt',
  );
  @override
  late final GeneratedColumn<DateTime> publishedAt = GeneratedColumn<DateTime>(
    'published_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readAtMeta = const VerificationMeta('readAt');
  @override
  late final GeneratedColumn<DateTime> readAt = GeneratedColumn<DateTime>(
    'read_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastPageReadMeta = const VerificationMeta(
    'lastPageRead',
  );
  @override
  late final GeneratedColumn<int> lastPageRead = GeneratedColumn<int>(
    'last_page_read',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta(
    'fetchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> fetchedAt = GeneratedColumn<DateTime>(
    'fetched_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _externalUrlMeta = const VerificationMeta(
    'externalUrl',
  );
  @override
  late final GeneratedColumn<String> externalUrl = GeneratedColumn<String>(
    'external_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bookmarkedMeta = const VerificationMeta(
    'bookmarked',
  );
  @override
  late final GeneratedColumn<bool> bookmarked = GeneratedColumn<bool>(
    'bookmarked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("bookmarked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _downloadStateMeta = const VerificationMeta(
    'downloadState',
  );
  @override
  late final GeneratedColumn<String> downloadState = GeneratedColumn<String>(
    'download_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _extraMeta = const VerificationMeta('extra');
  @override
  late final GeneratedColumn<String> extra = GeneratedColumn<String>(
    'extra',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    comicId,
    chapterId,
    name,
    volume,
    number,
    position,
    scanlator,
    language,
    url,
    pageCount,
    publishedAt,
    readAt,
    lastPageRead,
    fetchedAt,
    externalUrl,
    bookmarked,
    downloadState,
    extra,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapters';
  @override
  VerificationContext validateIntegrity(
    Insertable<Chapter> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('volume')) {
      context.handle(
        _volumeMeta,
        volume.isAcceptableOrUnknown(data['volume']!, _volumeMeta),
      );
    }
    if (data.containsKey('number')) {
      context.handle(
        _numberMeta,
        number.isAcceptableOrUnknown(data['number']!, _numberMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('scanlator')) {
      context.handle(
        _scanlatorMeta,
        scanlator.isAcceptableOrUnknown(data['scanlator']!, _scanlatorMeta),
      );
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    }
    if (data.containsKey('page_count')) {
      context.handle(
        _pageCountMeta,
        pageCount.isAcceptableOrUnknown(data['page_count']!, _pageCountMeta),
      );
    }
    if (data.containsKey('published_at')) {
      context.handle(
        _publishedAtMeta,
        publishedAt.isAcceptableOrUnknown(
          data['published_at']!,
          _publishedAtMeta,
        ),
      );
    }
    if (data.containsKey('read_at')) {
      context.handle(
        _readAtMeta,
        readAt.isAcceptableOrUnknown(data['read_at']!, _readAtMeta),
      );
    }
    if (data.containsKey('last_page_read')) {
      context.handle(
        _lastPageReadMeta,
        lastPageRead.isAcceptableOrUnknown(
          data['last_page_read']!,
          _lastPageReadMeta,
        ),
      );
    }
    if (data.containsKey('fetched_at')) {
      context.handle(
        _fetchedAtMeta,
        fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta),
      );
    }
    if (data.containsKey('external_url')) {
      context.handle(
        _externalUrlMeta,
        externalUrl.isAcceptableOrUnknown(
          data['external_url']!,
          _externalUrlMeta,
        ),
      );
    }
    if (data.containsKey('bookmarked')) {
      context.handle(
        _bookmarkedMeta,
        bookmarked.isAcceptableOrUnknown(data['bookmarked']!, _bookmarkedMeta),
      );
    }
    if (data.containsKey('download_state')) {
      context.handle(
        _downloadStateMeta,
        downloadState.isAcceptableOrUnknown(
          data['download_state']!,
          _downloadStateMeta,
        ),
      );
    }
    if (data.containsKey('extra')) {
      context.handle(
        _extraMeta,
        extra.isAcceptableOrUnknown(data['extra']!, _extraMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Chapter map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Chapter(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      volume: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}volume'],
      ),
      number: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}number'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      scanlator: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scanlator'],
      ),
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      ),
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      ),
      pageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_count'],
      ),
      publishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}published_at'],
      ),
      readAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}read_at'],
      ),
      lastPageRead: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_page_read'],
      )!,
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}fetched_at'],
      ),
      externalUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}external_url'],
      ),
      bookmarked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}bookmarked'],
      )!,
      downloadState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}download_state'],
      )!,
      extra: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extra'],
      ),
    );
  }

  @override
  $ChaptersTable createAlias(String alias) {
    return $ChaptersTable(attachedDatabase, alias);
  }
}

class Chapter extends DataClass implements Insertable<Chapter> {
  final String id;

  /// 所属漫画在书架表里的 id。
  final String comicId;
  final String chapterId;
  final String name;
  final String? volume;

  /// 话号，可能带小数（例如 7.5 话）。
  final double? number;

  /// 源内从第一话开始的顺序号，升序。
  final int position;
  final String? scanlator;
  final String? language;
  final String? url;
  final int? pageCount;
  final DateTime? publishedAt;

  /// 读完的时间；为空表示未读。
  final DateTime? readAt;

  /// 上次读到第几页（从 0 开始），用于“继续阅读”。
  final int lastPageRead;

  /// 第一次拉取到这一章的时间。
  final DateTime? fetchedAt;

  /// 只能在外部站点阅读时的地址。
  final String? externalUrl;
  final bool bookmarked;

  /// none / downloaded。
  final String downloadState;
  final String? extra;
  const Chapter({
    required this.id,
    required this.comicId,
    required this.chapterId,
    required this.name,
    this.volume,
    this.number,
    required this.position,
    this.scanlator,
    this.language,
    this.url,
    this.pageCount,
    this.publishedAt,
    this.readAt,
    required this.lastPageRead,
    this.fetchedAt,
    this.externalUrl,
    required this.bookmarked,
    required this.downloadState,
    this.extra,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['comic_id'] = Variable<String>(comicId);
    map['chapter_id'] = Variable<String>(chapterId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || volume != null) {
      map['volume'] = Variable<String>(volume);
    }
    if (!nullToAbsent || number != null) {
      map['number'] = Variable<double>(number);
    }
    map['position'] = Variable<int>(position);
    if (!nullToAbsent || scanlator != null) {
      map['scanlator'] = Variable<String>(scanlator);
    }
    if (!nullToAbsent || language != null) {
      map['language'] = Variable<String>(language);
    }
    if (!nullToAbsent || url != null) {
      map['url'] = Variable<String>(url);
    }
    if (!nullToAbsent || pageCount != null) {
      map['page_count'] = Variable<int>(pageCount);
    }
    if (!nullToAbsent || publishedAt != null) {
      map['published_at'] = Variable<DateTime>(publishedAt);
    }
    if (!nullToAbsent || readAt != null) {
      map['read_at'] = Variable<DateTime>(readAt);
    }
    map['last_page_read'] = Variable<int>(lastPageRead);
    if (!nullToAbsent || fetchedAt != null) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt);
    }
    if (!nullToAbsent || externalUrl != null) {
      map['external_url'] = Variable<String>(externalUrl);
    }
    map['bookmarked'] = Variable<bool>(bookmarked);
    map['download_state'] = Variable<String>(downloadState);
    if (!nullToAbsent || extra != null) {
      map['extra'] = Variable<String>(extra);
    }
    return map;
  }

  ChaptersCompanion toCompanion(bool nullToAbsent) {
    return ChaptersCompanion(
      id: Value(id),
      comicId: Value(comicId),
      chapterId: Value(chapterId),
      name: Value(name),
      volume: volume == null && nullToAbsent
          ? const Value.absent()
          : Value(volume),
      number: number == null && nullToAbsent
          ? const Value.absent()
          : Value(number),
      position: Value(position),
      scanlator: scanlator == null && nullToAbsent
          ? const Value.absent()
          : Value(scanlator),
      language: language == null && nullToAbsent
          ? const Value.absent()
          : Value(language),
      url: url == null && nullToAbsent ? const Value.absent() : Value(url),
      pageCount: pageCount == null && nullToAbsent
          ? const Value.absent()
          : Value(pageCount),
      publishedAt: publishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(publishedAt),
      readAt: readAt == null && nullToAbsent
          ? const Value.absent()
          : Value(readAt),
      lastPageRead: Value(lastPageRead),
      fetchedAt: fetchedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(fetchedAt),
      externalUrl: externalUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(externalUrl),
      bookmarked: Value(bookmarked),
      downloadState: Value(downloadState),
      extra: extra == null && nullToAbsent
          ? const Value.absent()
          : Value(extra),
    );
  }

  factory Chapter.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Chapter(
      id: serializer.fromJson<String>(json['id']),
      comicId: serializer.fromJson<String>(json['comicId']),
      chapterId: serializer.fromJson<String>(json['chapterId']),
      name: serializer.fromJson<String>(json['name']),
      volume: serializer.fromJson<String?>(json['volume']),
      number: serializer.fromJson<double?>(json['number']),
      position: serializer.fromJson<int>(json['position']),
      scanlator: serializer.fromJson<String?>(json['scanlator']),
      language: serializer.fromJson<String?>(json['language']),
      url: serializer.fromJson<String?>(json['url']),
      pageCount: serializer.fromJson<int?>(json['pageCount']),
      publishedAt: serializer.fromJson<DateTime?>(json['publishedAt']),
      readAt: serializer.fromJson<DateTime?>(json['readAt']),
      lastPageRead: serializer.fromJson<int>(json['lastPageRead']),
      fetchedAt: serializer.fromJson<DateTime?>(json['fetchedAt']),
      externalUrl: serializer.fromJson<String?>(json['externalUrl']),
      bookmarked: serializer.fromJson<bool>(json['bookmarked']),
      downloadState: serializer.fromJson<String>(json['downloadState']),
      extra: serializer.fromJson<String?>(json['extra']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'comicId': serializer.toJson<String>(comicId),
      'chapterId': serializer.toJson<String>(chapterId),
      'name': serializer.toJson<String>(name),
      'volume': serializer.toJson<String?>(volume),
      'number': serializer.toJson<double?>(number),
      'position': serializer.toJson<int>(position),
      'scanlator': serializer.toJson<String?>(scanlator),
      'language': serializer.toJson<String?>(language),
      'url': serializer.toJson<String?>(url),
      'pageCount': serializer.toJson<int?>(pageCount),
      'publishedAt': serializer.toJson<DateTime?>(publishedAt),
      'readAt': serializer.toJson<DateTime?>(readAt),
      'lastPageRead': serializer.toJson<int>(lastPageRead),
      'fetchedAt': serializer.toJson<DateTime?>(fetchedAt),
      'externalUrl': serializer.toJson<String?>(externalUrl),
      'bookmarked': serializer.toJson<bool>(bookmarked),
      'downloadState': serializer.toJson<String>(downloadState),
      'extra': serializer.toJson<String?>(extra),
    };
  }

  Chapter copyWith({
    String? id,
    String? comicId,
    String? chapterId,
    String? name,
    Value<String?> volume = const Value.absent(),
    Value<double?> number = const Value.absent(),
    int? position,
    Value<String?> scanlator = const Value.absent(),
    Value<String?> language = const Value.absent(),
    Value<String?> url = const Value.absent(),
    Value<int?> pageCount = const Value.absent(),
    Value<DateTime?> publishedAt = const Value.absent(),
    Value<DateTime?> readAt = const Value.absent(),
    int? lastPageRead,
    Value<DateTime?> fetchedAt = const Value.absent(),
    Value<String?> externalUrl = const Value.absent(),
    bool? bookmarked,
    String? downloadState,
    Value<String?> extra = const Value.absent(),
  }) => Chapter(
    id: id ?? this.id,
    comicId: comicId ?? this.comicId,
    chapterId: chapterId ?? this.chapterId,
    name: name ?? this.name,
    volume: volume.present ? volume.value : this.volume,
    number: number.present ? number.value : this.number,
    position: position ?? this.position,
    scanlator: scanlator.present ? scanlator.value : this.scanlator,
    language: language.present ? language.value : this.language,
    url: url.present ? url.value : this.url,
    pageCount: pageCount.present ? pageCount.value : this.pageCount,
    publishedAt: publishedAt.present ? publishedAt.value : this.publishedAt,
    readAt: readAt.present ? readAt.value : this.readAt,
    lastPageRead: lastPageRead ?? this.lastPageRead,
    fetchedAt: fetchedAt.present ? fetchedAt.value : this.fetchedAt,
    externalUrl: externalUrl.present ? externalUrl.value : this.externalUrl,
    bookmarked: bookmarked ?? this.bookmarked,
    downloadState: downloadState ?? this.downloadState,
    extra: extra.present ? extra.value : this.extra,
  );
  Chapter copyWithCompanion(ChaptersCompanion data) {
    return Chapter(
      id: data.id.present ? data.id.value : this.id,
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      name: data.name.present ? data.name.value : this.name,
      volume: data.volume.present ? data.volume.value : this.volume,
      number: data.number.present ? data.number.value : this.number,
      position: data.position.present ? data.position.value : this.position,
      scanlator: data.scanlator.present ? data.scanlator.value : this.scanlator,
      language: data.language.present ? data.language.value : this.language,
      url: data.url.present ? data.url.value : this.url,
      pageCount: data.pageCount.present ? data.pageCount.value : this.pageCount,
      publishedAt: data.publishedAt.present
          ? data.publishedAt.value
          : this.publishedAt,
      readAt: data.readAt.present ? data.readAt.value : this.readAt,
      lastPageRead: data.lastPageRead.present
          ? data.lastPageRead.value
          : this.lastPageRead,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
      externalUrl: data.externalUrl.present
          ? data.externalUrl.value
          : this.externalUrl,
      bookmarked: data.bookmarked.present
          ? data.bookmarked.value
          : this.bookmarked,
      downloadState: data.downloadState.present
          ? data.downloadState.value
          : this.downloadState,
      extra: data.extra.present ? data.extra.value : this.extra,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Chapter(')
          ..write('id: $id, ')
          ..write('comicId: $comicId, ')
          ..write('chapterId: $chapterId, ')
          ..write('name: $name, ')
          ..write('volume: $volume, ')
          ..write('number: $number, ')
          ..write('position: $position, ')
          ..write('scanlator: $scanlator, ')
          ..write('language: $language, ')
          ..write('url: $url, ')
          ..write('pageCount: $pageCount, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('readAt: $readAt, ')
          ..write('lastPageRead: $lastPageRead, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('externalUrl: $externalUrl, ')
          ..write('bookmarked: $bookmarked, ')
          ..write('downloadState: $downloadState, ')
          ..write('extra: $extra')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    comicId,
    chapterId,
    name,
    volume,
    number,
    position,
    scanlator,
    language,
    url,
    pageCount,
    publishedAt,
    readAt,
    lastPageRead,
    fetchedAt,
    externalUrl,
    bookmarked,
    downloadState,
    extra,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Chapter &&
          other.id == this.id &&
          other.comicId == this.comicId &&
          other.chapterId == this.chapterId &&
          other.name == this.name &&
          other.volume == this.volume &&
          other.number == this.number &&
          other.position == this.position &&
          other.scanlator == this.scanlator &&
          other.language == this.language &&
          other.url == this.url &&
          other.pageCount == this.pageCount &&
          other.publishedAt == this.publishedAt &&
          other.readAt == this.readAt &&
          other.lastPageRead == this.lastPageRead &&
          other.fetchedAt == this.fetchedAt &&
          other.externalUrl == this.externalUrl &&
          other.bookmarked == this.bookmarked &&
          other.downloadState == this.downloadState &&
          other.extra == this.extra);
}

class ChaptersCompanion extends UpdateCompanion<Chapter> {
  final Value<String> id;
  final Value<String> comicId;
  final Value<String> chapterId;
  final Value<String> name;
  final Value<String?> volume;
  final Value<double?> number;
  final Value<int> position;
  final Value<String?> scanlator;
  final Value<String?> language;
  final Value<String?> url;
  final Value<int?> pageCount;
  final Value<DateTime?> publishedAt;
  final Value<DateTime?> readAt;
  final Value<int> lastPageRead;
  final Value<DateTime?> fetchedAt;
  final Value<String?> externalUrl;
  final Value<bool> bookmarked;
  final Value<String> downloadState;
  final Value<String?> extra;
  final Value<int> rowid;
  const ChaptersCompanion({
    this.id = const Value.absent(),
    this.comicId = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.name = const Value.absent(),
    this.volume = const Value.absent(),
    this.number = const Value.absent(),
    this.position = const Value.absent(),
    this.scanlator = const Value.absent(),
    this.language = const Value.absent(),
    this.url = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.lastPageRead = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.externalUrl = const Value.absent(),
    this.bookmarked = const Value.absent(),
    this.downloadState = const Value.absent(),
    this.extra = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChaptersCompanion.insert({
    required String id,
    required String comicId,
    required String chapterId,
    required String name,
    this.volume = const Value.absent(),
    this.number = const Value.absent(),
    required int position,
    this.scanlator = const Value.absent(),
    this.language = const Value.absent(),
    this.url = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.lastPageRead = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.externalUrl = const Value.absent(),
    this.bookmarked = const Value.absent(),
    this.downloadState = const Value.absent(),
    this.extra = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       comicId = Value(comicId),
       chapterId = Value(chapterId),
       name = Value(name),
       position = Value(position);
  static Insertable<Chapter> custom({
    Expression<String>? id,
    Expression<String>? comicId,
    Expression<String>? chapterId,
    Expression<String>? name,
    Expression<String>? volume,
    Expression<double>? number,
    Expression<int>? position,
    Expression<String>? scanlator,
    Expression<String>? language,
    Expression<String>? url,
    Expression<int>? pageCount,
    Expression<DateTime>? publishedAt,
    Expression<DateTime>? readAt,
    Expression<int>? lastPageRead,
    Expression<DateTime>? fetchedAt,
    Expression<String>? externalUrl,
    Expression<bool>? bookmarked,
    Expression<String>? downloadState,
    Expression<String>? extra,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (comicId != null) 'comic_id': comicId,
      if (chapterId != null) 'chapter_id': chapterId,
      if (name != null) 'name': name,
      if (volume != null) 'volume': volume,
      if (number != null) 'number': number,
      if (position != null) 'position': position,
      if (scanlator != null) 'scanlator': scanlator,
      if (language != null) 'language': language,
      if (url != null) 'url': url,
      if (pageCount != null) 'page_count': pageCount,
      if (publishedAt != null) 'published_at': publishedAt,
      if (readAt != null) 'read_at': readAt,
      if (lastPageRead != null) 'last_page_read': lastPageRead,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (externalUrl != null) 'external_url': externalUrl,
      if (bookmarked != null) 'bookmarked': bookmarked,
      if (downloadState != null) 'download_state': downloadState,
      if (extra != null) 'extra': extra,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChaptersCompanion copyWith({
    Value<String>? id,
    Value<String>? comicId,
    Value<String>? chapterId,
    Value<String>? name,
    Value<String?>? volume,
    Value<double?>? number,
    Value<int>? position,
    Value<String?>? scanlator,
    Value<String?>? language,
    Value<String?>? url,
    Value<int?>? pageCount,
    Value<DateTime?>? publishedAt,
    Value<DateTime?>? readAt,
    Value<int>? lastPageRead,
    Value<DateTime?>? fetchedAt,
    Value<String?>? externalUrl,
    Value<bool>? bookmarked,
    Value<String>? downloadState,
    Value<String?>? extra,
    Value<int>? rowid,
  }) {
    return ChaptersCompanion(
      id: id ?? this.id,
      comicId: comicId ?? this.comicId,
      chapterId: chapterId ?? this.chapterId,
      name: name ?? this.name,
      volume: volume ?? this.volume,
      number: number ?? this.number,
      position: position ?? this.position,
      scanlator: scanlator ?? this.scanlator,
      language: language ?? this.language,
      url: url ?? this.url,
      pageCount: pageCount ?? this.pageCount,
      publishedAt: publishedAt ?? this.publishedAt,
      readAt: readAt ?? this.readAt,
      lastPageRead: lastPageRead ?? this.lastPageRead,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      externalUrl: externalUrl ?? this.externalUrl,
      bookmarked: bookmarked ?? this.bookmarked,
      downloadState: downloadState ?? this.downloadState,
      extra: extra ?? this.extra,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (chapterId.present) {
      map['chapter_id'] = Variable<String>(chapterId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (volume.present) {
      map['volume'] = Variable<String>(volume.value);
    }
    if (number.present) {
      map['number'] = Variable<double>(number.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (scanlator.present) {
      map['scanlator'] = Variable<String>(scanlator.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (pageCount.present) {
      map['page_count'] = Variable<int>(pageCount.value);
    }
    if (publishedAt.present) {
      map['published_at'] = Variable<DateTime>(publishedAt.value);
    }
    if (readAt.present) {
      map['read_at'] = Variable<DateTime>(readAt.value);
    }
    if (lastPageRead.present) {
      map['last_page_read'] = Variable<int>(lastPageRead.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt.value);
    }
    if (externalUrl.present) {
      map['external_url'] = Variable<String>(externalUrl.value);
    }
    if (bookmarked.present) {
      map['bookmarked'] = Variable<bool>(bookmarked.value);
    }
    if (downloadState.present) {
      map['download_state'] = Variable<String>(downloadState.value);
    }
    if (extra.present) {
      map['extra'] = Variable<String>(extra.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChaptersCompanion(')
          ..write('id: $id, ')
          ..write('comicId: $comicId, ')
          ..write('chapterId: $chapterId, ')
          ..write('name: $name, ')
          ..write('volume: $volume, ')
          ..write('number: $number, ')
          ..write('position: $position, ')
          ..write('scanlator: $scanlator, ')
          ..write('language: $language, ')
          ..write('url: $url, ')
          ..write('pageCount: $pageCount, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('readAt: $readAt, ')
          ..write('lastPageRead: $lastPageRead, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('externalUrl: $externalUrl, ')
          ..write('bookmarked: $bookmarked, ')
          ..write('downloadState: $downloadState, ')
          ..write('extra: $extra, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CollectionsTable extends Collections
    with TableInfo<$CollectionsTable, Collection> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CollectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _sortTypeMeta = const VerificationMeta(
    'sortType',
  );
  @override
  late final GeneratedColumn<String> sortType = GeneratedColumn<String>(
    'sort_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('dateAdded'),
  );
  static const VerificationMeta _sortAscendingMeta = const VerificationMeta(
    'sortAscending',
  );
  @override
  late final GeneratedColumn<bool> sortAscending = GeneratedColumn<bool>(
    'sort_ascending',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("sort_ascending" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    sortOrder,
    sortType,
    sortAscending,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'collections';
  @override
  VerificationContext validateIntegrity(
    Insertable<Collection> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('sort_type')) {
      context.handle(
        _sortTypeMeta,
        sortType.isAcceptableOrUnknown(data['sort_type']!, _sortTypeMeta),
      );
    }
    if (data.containsKey('sort_ascending')) {
      context.handle(
        _sortAscendingMeta,
        sortAscending.isAcceptableOrUnknown(
          data['sort_ascending']!,
          _sortAscendingMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Collection map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Collection(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      sortType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sort_type'],
      )!,
      sortAscending: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}sort_ascending'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $CollectionsTable createAlias(String alias) {
    return $CollectionsTable(attachedDatabase, alias);
  }
}

class Collection extends DataClass implements Insertable<Collection> {
  final int id;
  final String name;
  final int sortOrder;

  /// 排序方式的名字（`LibrarySort.name`），每个收藏夹各自记忆。
  final String sortType;
  final bool sortAscending;
  final DateTime createdAt;
  const Collection({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.sortType,
    required this.sortAscending,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['sort_type'] = Variable<String>(sortType);
    map['sort_ascending'] = Variable<bool>(sortAscending);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  CollectionsCompanion toCompanion(bool nullToAbsent) {
    return CollectionsCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      sortType: Value(sortType),
      sortAscending: Value(sortAscending),
      createdAt: Value(createdAt),
    );
  }

  factory Collection.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Collection(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      sortType: serializer.fromJson<String>(json['sortType']),
      sortAscending: serializer.fromJson<bool>(json['sortAscending']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'sortType': serializer.toJson<String>(sortType),
      'sortAscending': serializer.toJson<bool>(sortAscending),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Collection copyWith({
    int? id,
    String? name,
    int? sortOrder,
    String? sortType,
    bool? sortAscending,
    DateTime? createdAt,
  }) => Collection(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    sortType: sortType ?? this.sortType,
    sortAscending: sortAscending ?? this.sortAscending,
    createdAt: createdAt ?? this.createdAt,
  );
  Collection copyWithCompanion(CollectionsCompanion data) {
    return Collection(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      sortType: data.sortType.present ? data.sortType.value : this.sortType,
      sortAscending: data.sortAscending.present
          ? data.sortAscending.value
          : this.sortAscending,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Collection(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('sortType: $sortType, ')
          ..write('sortAscending: $sortAscending, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, sortOrder, sortType, sortAscending, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Collection &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.sortType == this.sortType &&
          other.sortAscending == this.sortAscending &&
          other.createdAt == this.createdAt);
}

class CollectionsCompanion extends UpdateCompanion<Collection> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<String> sortType;
  final Value<bool> sortAscending;
  final Value<DateTime> createdAt;
  const CollectionsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.sortType = const Value.absent(),
    this.sortAscending = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  CollectionsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.sortOrder = const Value.absent(),
    this.sortType = const Value.absent(),
    this.sortAscending = const Value.absent(),
    required DateTime createdAt,
  }) : name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<Collection> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<String>? sortType,
    Expression<bool>? sortAscending,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (sortType != null) 'sort_type': sortType,
      if (sortAscending != null) 'sort_ascending': sortAscending,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  CollectionsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<String>? sortType,
    Value<bool>? sortAscending,
    Value<DateTime>? createdAt,
  }) {
    return CollectionsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      sortType: sortType ?? this.sortType,
      sortAscending: sortAscending ?? this.sortAscending,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (sortType.present) {
      map['sort_type'] = Variable<String>(sortType.value);
    }
    if (sortAscending.present) {
      map['sort_ascending'] = Variable<bool>(sortAscending.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CollectionsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('sortType: $sortType, ')
          ..write('sortAscending: $sortAscending, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $ComicCollectionsTable extends ComicCollections
    with TableInfo<$ComicCollectionsTable, ComicCollection> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ComicCollectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _collectionIdMeta = const VerificationMeta(
    'collectionId',
  );
  @override
  late final GeneratedColumn<int> collectionId = GeneratedColumn<int>(
    'collection_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [comicId, collectionId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'comic_collections';
  @override
  VerificationContext validateIntegrity(
    Insertable<ComicCollection> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('collection_id')) {
      context.handle(
        _collectionIdMeta,
        collectionId.isAcceptableOrUnknown(
          data['collection_id']!,
          _collectionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_collectionIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {comicId, collectionId};
  @override
  ComicCollection map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ComicCollection(
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      collectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}collection_id'],
      )!,
    );
  }

  @override
  $ComicCollectionsTable createAlias(String alias) {
    return $ComicCollectionsTable(attachedDatabase, alias);
  }
}

class ComicCollection extends DataClass implements Insertable<ComicCollection> {
  final String comicId;
  final int collectionId;
  const ComicCollection({required this.comicId, required this.collectionId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['comic_id'] = Variable<String>(comicId);
    map['collection_id'] = Variable<int>(collectionId);
    return map;
  }

  ComicCollectionsCompanion toCompanion(bool nullToAbsent) {
    return ComicCollectionsCompanion(
      comicId: Value(comicId),
      collectionId: Value(collectionId),
    );
  }

  factory ComicCollection.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ComicCollection(
      comicId: serializer.fromJson<String>(json['comicId']),
      collectionId: serializer.fromJson<int>(json['collectionId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'comicId': serializer.toJson<String>(comicId),
      'collectionId': serializer.toJson<int>(collectionId),
    };
  }

  ComicCollection copyWith({String? comicId, int? collectionId}) =>
      ComicCollection(
        comicId: comicId ?? this.comicId,
        collectionId: collectionId ?? this.collectionId,
      );
  ComicCollection copyWithCompanion(ComicCollectionsCompanion data) {
    return ComicCollection(
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      collectionId: data.collectionId.present
          ? data.collectionId.value
          : this.collectionId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ComicCollection(')
          ..write('comicId: $comicId, ')
          ..write('collectionId: $collectionId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(comicId, collectionId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ComicCollection &&
          other.comicId == this.comicId &&
          other.collectionId == this.collectionId);
}

class ComicCollectionsCompanion extends UpdateCompanion<ComicCollection> {
  final Value<String> comicId;
  final Value<int> collectionId;
  final Value<int> rowid;
  const ComicCollectionsCompanion({
    this.comicId = const Value.absent(),
    this.collectionId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ComicCollectionsCompanion.insert({
    required String comicId,
    required int collectionId,
    this.rowid = const Value.absent(),
  }) : comicId = Value(comicId),
       collectionId = Value(collectionId);
  static Insertable<ComicCollection> custom({
    Expression<String>? comicId,
    Expression<int>? collectionId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (comicId != null) 'comic_id': comicId,
      if (collectionId != null) 'collection_id': collectionId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ComicCollectionsCompanion copyWith({
    Value<String>? comicId,
    Value<int>? collectionId,
    Value<int>? rowid,
  }) {
    return ComicCollectionsCompanion(
      comicId: comicId ?? this.comicId,
      collectionId: collectionId ?? this.collectionId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (collectionId.present) {
      map['collection_id'] = Variable<int>(collectionId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ComicCollectionsCompanion(')
          ..write('comicId: $comicId, ')
          ..write('collectionId: $collectionId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HistoryEntriesTable extends HistoryEntries
    with TableInfo<$HistoryEntriesTable, HistoryEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HistoryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<String> chapterId = GeneratedColumn<String>(
    'chapter_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chapterNameMeta = const VerificationMeta(
    'chapterName',
  );
  @override
  late final GeneratedColumn<String> chapterName = GeneratedColumn<String>(
    'chapter_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pageMeta = const VerificationMeta('page');
  @override
  late final GeneratedColumn<int> page = GeneratedColumn<int>(
    'page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pageCountMeta = const VerificationMeta(
    'pageCount',
  );
  @override
  late final GeneratedColumn<int> pageCount = GeneratedColumn<int>(
    'page_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _readAtMeta = const VerificationMeta('readAt');
  @override
  late final GeneratedColumn<DateTime> readAt = GeneratedColumn<DateTime>(
    'read_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    comicId,
    sourceId,
    title,
    cover,
    author,
    chapterId,
    chapterName,
    page,
    pageCount,
    readAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'history_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<HistoryEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    }
    if (data.containsKey('chapter_name')) {
      context.handle(
        _chapterNameMeta,
        chapterName.isAcceptableOrUnknown(
          data['chapter_name']!,
          _chapterNameMeta,
        ),
      );
    }
    if (data.containsKey('page')) {
      context.handle(
        _pageMeta,
        page.isAcceptableOrUnknown(data['page']!, _pageMeta),
      );
    }
    if (data.containsKey('page_count')) {
      context.handle(
        _pageCountMeta,
        pageCount.isAcceptableOrUnknown(data['page_count']!, _pageCountMeta),
      );
    }
    if (data.containsKey('read_at')) {
      context.handle(
        _readAtMeta,
        readAt.isAcceptableOrUnknown(data['read_at']!, _readAtMeta),
      );
    } else if (isInserting) {
      context.missing(_readAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {comicId};
  @override
  HistoryEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HistoryEntry(
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      ),
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_id'],
      ),
      chapterName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_name'],
      ),
      page: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page'],
      )!,
      pageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_count'],
      )!,
      readAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}read_at'],
      )!,
    );
  }

  @override
  $HistoryEntriesTable createAlias(String alias) {
    return $HistoryEntriesTable(attachedDatabase, alias);
  }
}

class HistoryEntry extends DataClass implements Insertable<HistoryEntry> {
  final String comicId;
  final String sourceId;
  final String title;
  final String? cover;
  final String? author;
  final String? chapterId;
  final String? chapterName;
  final int page;
  final int pageCount;
  final DateTime readAt;
  const HistoryEntry({
    required this.comicId,
    required this.sourceId,
    required this.title,
    this.cover,
    this.author,
    this.chapterId,
    this.chapterName,
    required this.page,
    required this.pageCount,
    required this.readAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['comic_id'] = Variable<String>(comicId);
    map['source_id'] = Variable<String>(sourceId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || chapterId != null) {
      map['chapter_id'] = Variable<String>(chapterId);
    }
    if (!nullToAbsent || chapterName != null) {
      map['chapter_name'] = Variable<String>(chapterName);
    }
    map['page'] = Variable<int>(page);
    map['page_count'] = Variable<int>(pageCount);
    map['read_at'] = Variable<DateTime>(readAt);
    return map;
  }

  HistoryEntriesCompanion toCompanion(bool nullToAbsent) {
    return HistoryEntriesCompanion(
      comicId: Value(comicId),
      sourceId: Value(sourceId),
      title: Value(title),
      cover: cover == null && nullToAbsent
          ? const Value.absent()
          : Value(cover),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      chapterId: chapterId == null && nullToAbsent
          ? const Value.absent()
          : Value(chapterId),
      chapterName: chapterName == null && nullToAbsent
          ? const Value.absent()
          : Value(chapterName),
      page: Value(page),
      pageCount: Value(pageCount),
      readAt: Value(readAt),
    );
  }

  factory HistoryEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HistoryEntry(
      comicId: serializer.fromJson<String>(json['comicId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      title: serializer.fromJson<String>(json['title']),
      cover: serializer.fromJson<String?>(json['cover']),
      author: serializer.fromJson<String?>(json['author']),
      chapterId: serializer.fromJson<String?>(json['chapterId']),
      chapterName: serializer.fromJson<String?>(json['chapterName']),
      page: serializer.fromJson<int>(json['page']),
      pageCount: serializer.fromJson<int>(json['pageCount']),
      readAt: serializer.fromJson<DateTime>(json['readAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'comicId': serializer.toJson<String>(comicId),
      'sourceId': serializer.toJson<String>(sourceId),
      'title': serializer.toJson<String>(title),
      'cover': serializer.toJson<String?>(cover),
      'author': serializer.toJson<String?>(author),
      'chapterId': serializer.toJson<String?>(chapterId),
      'chapterName': serializer.toJson<String?>(chapterName),
      'page': serializer.toJson<int>(page),
      'pageCount': serializer.toJson<int>(pageCount),
      'readAt': serializer.toJson<DateTime>(readAt),
    };
  }

  HistoryEntry copyWith({
    String? comicId,
    String? sourceId,
    String? title,
    Value<String?> cover = const Value.absent(),
    Value<String?> author = const Value.absent(),
    Value<String?> chapterId = const Value.absent(),
    Value<String?> chapterName = const Value.absent(),
    int? page,
    int? pageCount,
    DateTime? readAt,
  }) => HistoryEntry(
    comicId: comicId ?? this.comicId,
    sourceId: sourceId ?? this.sourceId,
    title: title ?? this.title,
    cover: cover.present ? cover.value : this.cover,
    author: author.present ? author.value : this.author,
    chapterId: chapterId.present ? chapterId.value : this.chapterId,
    chapterName: chapterName.present ? chapterName.value : this.chapterName,
    page: page ?? this.page,
    pageCount: pageCount ?? this.pageCount,
    readAt: readAt ?? this.readAt,
  );
  HistoryEntry copyWithCompanion(HistoryEntriesCompanion data) {
    return HistoryEntry(
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      title: data.title.present ? data.title.value : this.title,
      cover: data.cover.present ? data.cover.value : this.cover,
      author: data.author.present ? data.author.value : this.author,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      chapterName: data.chapterName.present
          ? data.chapterName.value
          : this.chapterName,
      page: data.page.present ? data.page.value : this.page,
      pageCount: data.pageCount.present ? data.pageCount.value : this.pageCount,
      readAt: data.readAt.present ? data.readAt.value : this.readAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HistoryEntry(')
          ..write('comicId: $comicId, ')
          ..write('sourceId: $sourceId, ')
          ..write('title: $title, ')
          ..write('cover: $cover, ')
          ..write('author: $author, ')
          ..write('chapterId: $chapterId, ')
          ..write('chapterName: $chapterName, ')
          ..write('page: $page, ')
          ..write('pageCount: $pageCount, ')
          ..write('readAt: $readAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    comicId,
    sourceId,
    title,
    cover,
    author,
    chapterId,
    chapterName,
    page,
    pageCount,
    readAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HistoryEntry &&
          other.comicId == this.comicId &&
          other.sourceId == this.sourceId &&
          other.title == this.title &&
          other.cover == this.cover &&
          other.author == this.author &&
          other.chapterId == this.chapterId &&
          other.chapterName == this.chapterName &&
          other.page == this.page &&
          other.pageCount == this.pageCount &&
          other.readAt == this.readAt);
}

class HistoryEntriesCompanion extends UpdateCompanion<HistoryEntry> {
  final Value<String> comicId;
  final Value<String> sourceId;
  final Value<String> title;
  final Value<String?> cover;
  final Value<String?> author;
  final Value<String?> chapterId;
  final Value<String?> chapterName;
  final Value<int> page;
  final Value<int> pageCount;
  final Value<DateTime> readAt;
  final Value<int> rowid;
  const HistoryEntriesCompanion({
    this.comicId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.title = const Value.absent(),
    this.cover = const Value.absent(),
    this.author = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.chapterName = const Value.absent(),
    this.page = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.readAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HistoryEntriesCompanion.insert({
    required String comicId,
    required String sourceId,
    required String title,
    this.cover = const Value.absent(),
    this.author = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.chapterName = const Value.absent(),
    this.page = const Value.absent(),
    this.pageCount = const Value.absent(),
    required DateTime readAt,
    this.rowid = const Value.absent(),
  }) : comicId = Value(comicId),
       sourceId = Value(sourceId),
       title = Value(title),
       readAt = Value(readAt);
  static Insertable<HistoryEntry> custom({
    Expression<String>? comicId,
    Expression<String>? sourceId,
    Expression<String>? title,
    Expression<String>? cover,
    Expression<String>? author,
    Expression<String>? chapterId,
    Expression<String>? chapterName,
    Expression<int>? page,
    Expression<int>? pageCount,
    Expression<DateTime>? readAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (comicId != null) 'comic_id': comicId,
      if (sourceId != null) 'source_id': sourceId,
      if (title != null) 'title': title,
      if (cover != null) 'cover': cover,
      if (author != null) 'author': author,
      if (chapterId != null) 'chapter_id': chapterId,
      if (chapterName != null) 'chapter_name': chapterName,
      if (page != null) 'page': page,
      if (pageCount != null) 'page_count': pageCount,
      if (readAt != null) 'read_at': readAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HistoryEntriesCompanion copyWith({
    Value<String>? comicId,
    Value<String>? sourceId,
    Value<String>? title,
    Value<String?>? cover,
    Value<String?>? author,
    Value<String?>? chapterId,
    Value<String?>? chapterName,
    Value<int>? page,
    Value<int>? pageCount,
    Value<DateTime>? readAt,
    Value<int>? rowid,
  }) {
    return HistoryEntriesCompanion(
      comicId: comicId ?? this.comicId,
      sourceId: sourceId ?? this.sourceId,
      title: title ?? this.title,
      cover: cover ?? this.cover,
      author: author ?? this.author,
      chapterId: chapterId ?? this.chapterId,
      chapterName: chapterName ?? this.chapterName,
      page: page ?? this.page,
      pageCount: pageCount ?? this.pageCount,
      readAt: readAt ?? this.readAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (chapterId.present) {
      map['chapter_id'] = Variable<String>(chapterId.value);
    }
    if (chapterName.present) {
      map['chapter_name'] = Variable<String>(chapterName.value);
    }
    if (page.present) {
      map['page'] = Variable<int>(page.value);
    }
    if (pageCount.present) {
      map['page_count'] = Variable<int>(pageCount.value);
    }
    if (readAt.present) {
      map['read_at'] = Variable<DateTime>(readAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HistoryEntriesCompanion(')
          ..write('comicId: $comicId, ')
          ..write('sourceId: $sourceId, ')
          ..write('title: $title, ')
          ..write('cover: $cover, ')
          ..write('author: $author, ')
          ..write('chapterId: $chapterId, ')
          ..write('chapterName: $chapterName, ')
          ..write('page: $page, ')
          ..write('pageCount: $pageCount, ')
          ..write('readAt: $readAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DownloadTasksTable extends DownloadTasks
    with TableInfo<$DownloadTasksTable, DownloadTask> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DownloadTasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<String> chapterId = GeneratedColumn<String>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterNameMeta = const VerificationMeta(
    'chapterName',
  );
  @override
  late final GeneratedColumn<String> chapterName = GeneratedColumn<String>(
    'chapter_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicTitleMeta = const VerificationMeta(
    'comicTitle',
  );
  @override
  late final GeneratedColumn<String> comicTitle = GeneratedColumn<String>(
    'comic_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('queued'),
  );
  static const VerificationMeta _totalPagesMeta = const VerificationMeta(
    'totalPages',
  );
  @override
  late final GeneratedColumn<int> totalPages = GeneratedColumn<int>(
    'total_pages',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _downloadedPagesMeta = const VerificationMeta(
    'downloadedPages',
  );
  @override
  late final GeneratedColumn<int> downloadedPages = GeneratedColumn<int>(
    'downloaded_pages',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _downloadedBytesMeta = const VerificationMeta(
    'downloadedBytes',
  );
  @override
  late final GeneratedColumn<int> downloadedBytes = GeneratedColumn<int>(
    'downloaded_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _errorMeta = const VerificationMeta('error');
  @override
  late final GeneratedColumn<String> error = GeneratedColumn<String>(
    'error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sourceId,
    comicId,
    sequence,
    chapterId,
    chapterName,
    comicTitle,
    cover,
    state,
    totalPages,
    downloadedPages,
    downloadedBytes,
    attempts,
    error,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'download_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DownloadTask> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sequenceMeta);
    }
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('chapter_name')) {
      context.handle(
        _chapterNameMeta,
        chapterName.isAcceptableOrUnknown(
          data['chapter_name']!,
          _chapterNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_chapterNameMeta);
    }
    if (data.containsKey('comic_title')) {
      context.handle(
        _comicTitleMeta,
        comicTitle.isAcceptableOrUnknown(data['comic_title']!, _comicTitleMeta),
      );
    } else if (isInserting) {
      context.missing(_comicTitleMeta);
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('total_pages')) {
      context.handle(
        _totalPagesMeta,
        totalPages.isAcceptableOrUnknown(data['total_pages']!, _totalPagesMeta),
      );
    }
    if (data.containsKey('downloaded_pages')) {
      context.handle(
        _downloadedPagesMeta,
        downloadedPages.isAcceptableOrUnknown(
          data['downloaded_pages']!,
          _downloadedPagesMeta,
        ),
      );
    }
    if (data.containsKey('downloaded_bytes')) {
      context.handle(
        _downloadedBytesMeta,
        downloadedBytes.isAcceptableOrUnknown(
          data['downloaded_bytes']!,
          _downloadedBytesMeta,
        ),
      );
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('error')) {
      context.handle(
        _errorMeta,
        error.isAcceptableOrUnknown(data['error']!, _errorMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DownloadTask map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DownloadTask(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_id'],
      )!,
      chapterName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_name'],
      )!,
      comicTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_title'],
      )!,
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      ),
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      totalPages: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_pages'],
      )!,
      downloadedPages: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}downloaded_pages'],
      )!,
      downloadedBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}downloaded_bytes'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      error: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $DownloadTasksTable createAlias(String alias) {
    return $DownloadTasksTable(attachedDatabase, alias);
  }
}

class DownloadTask extends DataClass implements Insertable<DownloadTask> {
  final String id;
  final String sourceId;

  /// 漫画在本地的 id（`<sourceId>/<comicId>`）。
  final String comicId;

  /// 入队顺序，越小的越先下载。
  final int sequence;
  final String chapterId;
  final String chapterName;
  final String comicTitle;
  final String? cover;

  /// queued / running / paused / done / failed。
  final String state;
  final int totalPages;
  final int downloadedPages;
  final int downloadedBytes;
  final int attempts;
  final String? error;
  final DateTime createdAt;
  final DateTime updatedAt;
  const DownloadTask({
    required this.id,
    required this.sourceId,
    required this.comicId,
    required this.sequence,
    required this.chapterId,
    required this.chapterName,
    required this.comicTitle,
    this.cover,
    required this.state,
    required this.totalPages,
    required this.downloadedPages,
    required this.downloadedBytes,
    required this.attempts,
    this.error,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['source_id'] = Variable<String>(sourceId);
    map['comic_id'] = Variable<String>(comicId);
    map['sequence'] = Variable<int>(sequence);
    map['chapter_id'] = Variable<String>(chapterId);
    map['chapter_name'] = Variable<String>(chapterName);
    map['comic_title'] = Variable<String>(comicTitle);
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    map['state'] = Variable<String>(state);
    map['total_pages'] = Variable<int>(totalPages);
    map['downloaded_pages'] = Variable<int>(downloadedPages);
    map['downloaded_bytes'] = Variable<int>(downloadedBytes);
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || error != null) {
      map['error'] = Variable<String>(error);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  DownloadTasksCompanion toCompanion(bool nullToAbsent) {
    return DownloadTasksCompanion(
      id: Value(id),
      sourceId: Value(sourceId),
      comicId: Value(comicId),
      sequence: Value(sequence),
      chapterId: Value(chapterId),
      chapterName: Value(chapterName),
      comicTitle: Value(comicTitle),
      cover: cover == null && nullToAbsent
          ? const Value.absent()
          : Value(cover),
      state: Value(state),
      totalPages: Value(totalPages),
      downloadedPages: Value(downloadedPages),
      downloadedBytes: Value(downloadedBytes),
      attempts: Value(attempts),
      error: error == null && nullToAbsent
          ? const Value.absent()
          : Value(error),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory DownloadTask.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DownloadTask(
      id: serializer.fromJson<String>(json['id']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      comicId: serializer.fromJson<String>(json['comicId']),
      sequence: serializer.fromJson<int>(json['sequence']),
      chapterId: serializer.fromJson<String>(json['chapterId']),
      chapterName: serializer.fromJson<String>(json['chapterName']),
      comicTitle: serializer.fromJson<String>(json['comicTitle']),
      cover: serializer.fromJson<String?>(json['cover']),
      state: serializer.fromJson<String>(json['state']),
      totalPages: serializer.fromJson<int>(json['totalPages']),
      downloadedPages: serializer.fromJson<int>(json['downloadedPages']),
      downloadedBytes: serializer.fromJson<int>(json['downloadedBytes']),
      attempts: serializer.fromJson<int>(json['attempts']),
      error: serializer.fromJson<String?>(json['error']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sourceId': serializer.toJson<String>(sourceId),
      'comicId': serializer.toJson<String>(comicId),
      'sequence': serializer.toJson<int>(sequence),
      'chapterId': serializer.toJson<String>(chapterId),
      'chapterName': serializer.toJson<String>(chapterName),
      'comicTitle': serializer.toJson<String>(comicTitle),
      'cover': serializer.toJson<String?>(cover),
      'state': serializer.toJson<String>(state),
      'totalPages': serializer.toJson<int>(totalPages),
      'downloadedPages': serializer.toJson<int>(downloadedPages),
      'downloadedBytes': serializer.toJson<int>(downloadedBytes),
      'attempts': serializer.toJson<int>(attempts),
      'error': serializer.toJson<String?>(error),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  DownloadTask copyWith({
    String? id,
    String? sourceId,
    String? comicId,
    int? sequence,
    String? chapterId,
    String? chapterName,
    String? comicTitle,
    Value<String?> cover = const Value.absent(),
    String? state,
    int? totalPages,
    int? downloadedPages,
    int? downloadedBytes,
    int? attempts,
    Value<String?> error = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => DownloadTask(
    id: id ?? this.id,
    sourceId: sourceId ?? this.sourceId,
    comicId: comicId ?? this.comicId,
    sequence: sequence ?? this.sequence,
    chapterId: chapterId ?? this.chapterId,
    chapterName: chapterName ?? this.chapterName,
    comicTitle: comicTitle ?? this.comicTitle,
    cover: cover.present ? cover.value : this.cover,
    state: state ?? this.state,
    totalPages: totalPages ?? this.totalPages,
    downloadedPages: downloadedPages ?? this.downloadedPages,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    attempts: attempts ?? this.attempts,
    error: error.present ? error.value : this.error,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  DownloadTask copyWithCompanion(DownloadTasksCompanion data) {
    return DownloadTask(
      id: data.id.present ? data.id.value : this.id,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      chapterName: data.chapterName.present
          ? data.chapterName.value
          : this.chapterName,
      comicTitle: data.comicTitle.present
          ? data.comicTitle.value
          : this.comicTitle,
      cover: data.cover.present ? data.cover.value : this.cover,
      state: data.state.present ? data.state.value : this.state,
      totalPages: data.totalPages.present
          ? data.totalPages.value
          : this.totalPages,
      downloadedPages: data.downloadedPages.present
          ? data.downloadedPages.value
          : this.downloadedPages,
      downloadedBytes: data.downloadedBytes.present
          ? data.downloadedBytes.value
          : this.downloadedBytes,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      error: data.error.present ? data.error.value : this.error,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTask(')
          ..write('id: $id, ')
          ..write('sourceId: $sourceId, ')
          ..write('comicId: $comicId, ')
          ..write('sequence: $sequence, ')
          ..write('chapterId: $chapterId, ')
          ..write('chapterName: $chapterName, ')
          ..write('comicTitle: $comicTitle, ')
          ..write('cover: $cover, ')
          ..write('state: $state, ')
          ..write('totalPages: $totalPages, ')
          ..write('downloadedPages: $downloadedPages, ')
          ..write('downloadedBytes: $downloadedBytes, ')
          ..write('attempts: $attempts, ')
          ..write('error: $error, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sourceId,
    comicId,
    sequence,
    chapterId,
    chapterName,
    comicTitle,
    cover,
    state,
    totalPages,
    downloadedPages,
    downloadedBytes,
    attempts,
    error,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DownloadTask &&
          other.id == this.id &&
          other.sourceId == this.sourceId &&
          other.comicId == this.comicId &&
          other.sequence == this.sequence &&
          other.chapterId == this.chapterId &&
          other.chapterName == this.chapterName &&
          other.comicTitle == this.comicTitle &&
          other.cover == this.cover &&
          other.state == this.state &&
          other.totalPages == this.totalPages &&
          other.downloadedPages == this.downloadedPages &&
          other.downloadedBytes == this.downloadedBytes &&
          other.attempts == this.attempts &&
          other.error == this.error &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class DownloadTasksCompanion extends UpdateCompanion<DownloadTask> {
  final Value<String> id;
  final Value<String> sourceId;
  final Value<String> comicId;
  final Value<int> sequence;
  final Value<String> chapterId;
  final Value<String> chapterName;
  final Value<String> comicTitle;
  final Value<String?> cover;
  final Value<String> state;
  final Value<int> totalPages;
  final Value<int> downloadedPages;
  final Value<int> downloadedBytes;
  final Value<int> attempts;
  final Value<String?> error;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const DownloadTasksCompanion({
    this.id = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.comicId = const Value.absent(),
    this.sequence = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.chapterName = const Value.absent(),
    this.comicTitle = const Value.absent(),
    this.cover = const Value.absent(),
    this.state = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.downloadedPages = const Value.absent(),
    this.downloadedBytes = const Value.absent(),
    this.attempts = const Value.absent(),
    this.error = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DownloadTasksCompanion.insert({
    required String id,
    required String sourceId,
    required String comicId,
    required int sequence,
    required String chapterId,
    required String chapterName,
    required String comicTitle,
    this.cover = const Value.absent(),
    this.state = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.downloadedPages = const Value.absent(),
    this.downloadedBytes = const Value.absent(),
    this.attempts = const Value.absent(),
    this.error = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sourceId = Value(sourceId),
       comicId = Value(comicId),
       sequence = Value(sequence),
       chapterId = Value(chapterId),
       chapterName = Value(chapterName),
       comicTitle = Value(comicTitle),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<DownloadTask> custom({
    Expression<String>? id,
    Expression<String>? sourceId,
    Expression<String>? comicId,
    Expression<int>? sequence,
    Expression<String>? chapterId,
    Expression<String>? chapterName,
    Expression<String>? comicTitle,
    Expression<String>? cover,
    Expression<String>? state,
    Expression<int>? totalPages,
    Expression<int>? downloadedPages,
    Expression<int>? downloadedBytes,
    Expression<int>? attempts,
    Expression<String>? error,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sourceId != null) 'source_id': sourceId,
      if (comicId != null) 'comic_id': comicId,
      if (sequence != null) 'sequence': sequence,
      if (chapterId != null) 'chapter_id': chapterId,
      if (chapterName != null) 'chapter_name': chapterName,
      if (comicTitle != null) 'comic_title': comicTitle,
      if (cover != null) 'cover': cover,
      if (state != null) 'state': state,
      if (totalPages != null) 'total_pages': totalPages,
      if (downloadedPages != null) 'downloaded_pages': downloadedPages,
      if (downloadedBytes != null) 'downloaded_bytes': downloadedBytes,
      if (attempts != null) 'attempts': attempts,
      if (error != null) 'error': error,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DownloadTasksCompanion copyWith({
    Value<String>? id,
    Value<String>? sourceId,
    Value<String>? comicId,
    Value<int>? sequence,
    Value<String>? chapterId,
    Value<String>? chapterName,
    Value<String>? comicTitle,
    Value<String?>? cover,
    Value<String>? state,
    Value<int>? totalPages,
    Value<int>? downloadedPages,
    Value<int>? downloadedBytes,
    Value<int>? attempts,
    Value<String?>? error,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return DownloadTasksCompanion(
      id: id ?? this.id,
      sourceId: sourceId ?? this.sourceId,
      comicId: comicId ?? this.comicId,
      sequence: sequence ?? this.sequence,
      chapterId: chapterId ?? this.chapterId,
      chapterName: chapterName ?? this.chapterName,
      comicTitle: comicTitle ?? this.comicTitle,
      cover: cover ?? this.cover,
      state: state ?? this.state,
      totalPages: totalPages ?? this.totalPages,
      downloadedPages: downloadedPages ?? this.downloadedPages,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      attempts: attempts ?? this.attempts,
      error: error ?? this.error,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (chapterId.present) {
      map['chapter_id'] = Variable<String>(chapterId.value);
    }
    if (chapterName.present) {
      map['chapter_name'] = Variable<String>(chapterName.value);
    }
    if (comicTitle.present) {
      map['comic_title'] = Variable<String>(comicTitle.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (totalPages.present) {
      map['total_pages'] = Variable<int>(totalPages.value);
    }
    if (downloadedPages.present) {
      map['downloaded_pages'] = Variable<int>(downloadedPages.value);
    }
    if (downloadedBytes.present) {
      map['downloaded_bytes'] = Variable<int>(downloadedBytes.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (error.present) {
      map['error'] = Variable<String>(error.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTasksCompanion(')
          ..write('id: $id, ')
          ..write('sourceId: $sourceId, ')
          ..write('comicId: $comicId, ')
          ..write('sequence: $sequence, ')
          ..write('chapterId: $chapterId, ')
          ..write('chapterName: $chapterName, ')
          ..write('comicTitle: $comicTitle, ')
          ..write('cover: $cover, ')
          ..write('state: $state, ')
          ..write('totalPages: $totalPages, ')
          ..write('downloadedPages: $downloadedPages, ')
          ..write('downloadedBytes: $downloadedBytes, ')
          ..write('attempts: $attempts, ')
          ..write('error: $error, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TrackItemsTable extends TrackItems
    with TableInfo<$TrackItemsTable, TrackItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TrackItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _trackerIdMeta = const VerificationMeta(
    'trackerId',
  );
  @override
  late final GeneratedColumn<String> trackerId = GeneratedColumn<String>(
    'tracker_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remoteIdMeta = const VerificationMeta(
    'remoteId',
  );
  @override
  late final GeneratedColumn<String> remoteId = GeneratedColumn<String>(
    'remote_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remoteTitleMeta = const VerificationMeta(
    'remoteTitle',
  );
  @override
  late final GeneratedColumn<String> remoteTitle = GeneratedColumn<String>(
    'remote_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remoteCoverMeta = const VerificationMeta(
    'remoteCover',
  );
  @override
  late final GeneratedColumn<String> remoteCover = GeneratedColumn<String>(
    'remote_cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remoteUrlMeta = const VerificationMeta(
    'remoteUrl',
  );
  @override
  late final GeneratedColumn<String> remoteUrl = GeneratedColumn<String>(
    'remote_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _progressMeta = const VerificationMeta(
    'progress',
  );
  @override
  late final GeneratedColumn<double> progress = GeneratedColumn<double>(
    'progress',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _remoteTotalMeta = const VerificationMeta(
    'remoteTotal',
  );
  @override
  late final GeneratedColumn<int> remoteTotal = GeneratedColumn<int>(
    'remote_total',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _scoreMeta = const VerificationMeta('score');
  @override
  late final GeneratedColumn<int> score = GeneratedColumn<int>(
    'score',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _autoSyncMeta = const VerificationMeta(
    'autoSync',
  );
  @override
  late final GeneratedColumn<bool> autoSync = GeneratedColumn<bool>(
    'auto_sync',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("auto_sync" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _lastSyncedAtMeta = const VerificationMeta(
    'lastSyncedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastSyncedAt = GeneratedColumn<DateTime>(
    'last_synced_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    comicId,
    trackerId,
    remoteId,
    remoteTitle,
    remoteCover,
    remoteUrl,
    status,
    progress,
    remoteTotal,
    score,
    autoSync,
    lastSyncedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'track_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<TrackItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    }
    if (data.containsKey('tracker_id')) {
      context.handle(
        _trackerIdMeta,
        trackerId.isAcceptableOrUnknown(data['tracker_id']!, _trackerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_trackerIdMeta);
    }
    if (data.containsKey('remote_id')) {
      context.handle(
        _remoteIdMeta,
        remoteId.isAcceptableOrUnknown(data['remote_id']!, _remoteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_remoteIdMeta);
    }
    if (data.containsKey('remote_title')) {
      context.handle(
        _remoteTitleMeta,
        remoteTitle.isAcceptableOrUnknown(
          data['remote_title']!,
          _remoteTitleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_remoteTitleMeta);
    }
    if (data.containsKey('remote_cover')) {
      context.handle(
        _remoteCoverMeta,
        remoteCover.isAcceptableOrUnknown(
          data['remote_cover']!,
          _remoteCoverMeta,
        ),
      );
    }
    if (data.containsKey('remote_url')) {
      context.handle(
        _remoteUrlMeta,
        remoteUrl.isAcceptableOrUnknown(data['remote_url']!, _remoteUrlMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('progress')) {
      context.handle(
        _progressMeta,
        progress.isAcceptableOrUnknown(data['progress']!, _progressMeta),
      );
    }
    if (data.containsKey('remote_total')) {
      context.handle(
        _remoteTotalMeta,
        remoteTotal.isAcceptableOrUnknown(
          data['remote_total']!,
          _remoteTotalMeta,
        ),
      );
    }
    if (data.containsKey('score')) {
      context.handle(
        _scoreMeta,
        score.isAcceptableOrUnknown(data['score']!, _scoreMeta),
      );
    }
    if (data.containsKey('auto_sync')) {
      context.handle(
        _autoSyncMeta,
        autoSync.isAcceptableOrUnknown(data['auto_sync']!, _autoSyncMeta),
      );
    }
    if (data.containsKey('last_synced_at')) {
      context.handle(
        _lastSyncedAtMeta,
        lastSyncedAt.isAcceptableOrUnknown(
          data['last_synced_at']!,
          _lastSyncedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {comicId, trackerId},
  ];
  @override
  TrackItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TrackItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      ),
      trackerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tracker_id'],
      )!,
      remoteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_id'],
      )!,
      remoteTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_title'],
      )!,
      remoteCover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_cover'],
      ),
      remoteUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_url'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      progress: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress'],
      )!,
      remoteTotal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remote_total'],
      ),
      score: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}score'],
      ),
      autoSync: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_sync'],
      )!,
      lastSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_synced_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $TrackItemsTable createAlias(String alias) {
    return $TrackItemsTable(attachedDatabase, alias);
  }
}

class TrackItem extends DataClass implements Insertable<TrackItem> {
  final int id;

  /// 本地书架里的漫画 id；还没绑定本地漫画时为空。
  final String? comicId;

  /// 提供追踪能力的源，例如 bangumi。
  final String trackerId;
  final String remoteId;
  final String remoteTitle;
  final String? remoteCover;
  final String? remoteUrl;

  /// 追踪源自己定义的状态编号。
  final int status;
  final double progress;

  /// 远端条目的总话数；不知道时为空。
  final int? remoteTotal;
  final int? score;
  final bool autoSync;
  final DateTime? lastSyncedAt;
  final DateTime createdAt;
  const TrackItem({
    required this.id,
    this.comicId,
    required this.trackerId,
    required this.remoteId,
    required this.remoteTitle,
    this.remoteCover,
    this.remoteUrl,
    required this.status,
    required this.progress,
    this.remoteTotal,
    this.score,
    required this.autoSync,
    this.lastSyncedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || comicId != null) {
      map['comic_id'] = Variable<String>(comicId);
    }
    map['tracker_id'] = Variable<String>(trackerId);
    map['remote_id'] = Variable<String>(remoteId);
    map['remote_title'] = Variable<String>(remoteTitle);
    if (!nullToAbsent || remoteCover != null) {
      map['remote_cover'] = Variable<String>(remoteCover);
    }
    if (!nullToAbsent || remoteUrl != null) {
      map['remote_url'] = Variable<String>(remoteUrl);
    }
    map['status'] = Variable<int>(status);
    map['progress'] = Variable<double>(progress);
    if (!nullToAbsent || remoteTotal != null) {
      map['remote_total'] = Variable<int>(remoteTotal);
    }
    if (!nullToAbsent || score != null) {
      map['score'] = Variable<int>(score);
    }
    map['auto_sync'] = Variable<bool>(autoSync);
    if (!nullToAbsent || lastSyncedAt != null) {
      map['last_synced_at'] = Variable<DateTime>(lastSyncedAt);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  TrackItemsCompanion toCompanion(bool nullToAbsent) {
    return TrackItemsCompanion(
      id: Value(id),
      comicId: comicId == null && nullToAbsent
          ? const Value.absent()
          : Value(comicId),
      trackerId: Value(trackerId),
      remoteId: Value(remoteId),
      remoteTitle: Value(remoteTitle),
      remoteCover: remoteCover == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteCover),
      remoteUrl: remoteUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteUrl),
      status: Value(status),
      progress: Value(progress),
      remoteTotal: remoteTotal == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteTotal),
      score: score == null && nullToAbsent
          ? const Value.absent()
          : Value(score),
      autoSync: Value(autoSync),
      lastSyncedAt: lastSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncedAt),
      createdAt: Value(createdAt),
    );
  }

  factory TrackItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TrackItem(
      id: serializer.fromJson<int>(json['id']),
      comicId: serializer.fromJson<String?>(json['comicId']),
      trackerId: serializer.fromJson<String>(json['trackerId']),
      remoteId: serializer.fromJson<String>(json['remoteId']),
      remoteTitle: serializer.fromJson<String>(json['remoteTitle']),
      remoteCover: serializer.fromJson<String?>(json['remoteCover']),
      remoteUrl: serializer.fromJson<String?>(json['remoteUrl']),
      status: serializer.fromJson<int>(json['status']),
      progress: serializer.fromJson<double>(json['progress']),
      remoteTotal: serializer.fromJson<int?>(json['remoteTotal']),
      score: serializer.fromJson<int?>(json['score']),
      autoSync: serializer.fromJson<bool>(json['autoSync']),
      lastSyncedAt: serializer.fromJson<DateTime?>(json['lastSyncedAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'comicId': serializer.toJson<String?>(comicId),
      'trackerId': serializer.toJson<String>(trackerId),
      'remoteId': serializer.toJson<String>(remoteId),
      'remoteTitle': serializer.toJson<String>(remoteTitle),
      'remoteCover': serializer.toJson<String?>(remoteCover),
      'remoteUrl': serializer.toJson<String?>(remoteUrl),
      'status': serializer.toJson<int>(status),
      'progress': serializer.toJson<double>(progress),
      'remoteTotal': serializer.toJson<int?>(remoteTotal),
      'score': serializer.toJson<int?>(score),
      'autoSync': serializer.toJson<bool>(autoSync),
      'lastSyncedAt': serializer.toJson<DateTime?>(lastSyncedAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  TrackItem copyWith({
    int? id,
    Value<String?> comicId = const Value.absent(),
    String? trackerId,
    String? remoteId,
    String? remoteTitle,
    Value<String?> remoteCover = const Value.absent(),
    Value<String?> remoteUrl = const Value.absent(),
    int? status,
    double? progress,
    Value<int?> remoteTotal = const Value.absent(),
    Value<int?> score = const Value.absent(),
    bool? autoSync,
    Value<DateTime?> lastSyncedAt = const Value.absent(),
    DateTime? createdAt,
  }) => TrackItem(
    id: id ?? this.id,
    comicId: comicId.present ? comicId.value : this.comicId,
    trackerId: trackerId ?? this.trackerId,
    remoteId: remoteId ?? this.remoteId,
    remoteTitle: remoteTitle ?? this.remoteTitle,
    remoteCover: remoteCover.present ? remoteCover.value : this.remoteCover,
    remoteUrl: remoteUrl.present ? remoteUrl.value : this.remoteUrl,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    remoteTotal: remoteTotal.present ? remoteTotal.value : this.remoteTotal,
    score: score.present ? score.value : this.score,
    autoSync: autoSync ?? this.autoSync,
    lastSyncedAt: lastSyncedAt.present ? lastSyncedAt.value : this.lastSyncedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  TrackItem copyWithCompanion(TrackItemsCompanion data) {
    return TrackItem(
      id: data.id.present ? data.id.value : this.id,
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      trackerId: data.trackerId.present ? data.trackerId.value : this.trackerId,
      remoteId: data.remoteId.present ? data.remoteId.value : this.remoteId,
      remoteTitle: data.remoteTitle.present
          ? data.remoteTitle.value
          : this.remoteTitle,
      remoteCover: data.remoteCover.present
          ? data.remoteCover.value
          : this.remoteCover,
      remoteUrl: data.remoteUrl.present ? data.remoteUrl.value : this.remoteUrl,
      status: data.status.present ? data.status.value : this.status,
      progress: data.progress.present ? data.progress.value : this.progress,
      remoteTotal: data.remoteTotal.present
          ? data.remoteTotal.value
          : this.remoteTotal,
      score: data.score.present ? data.score.value : this.score,
      autoSync: data.autoSync.present ? data.autoSync.value : this.autoSync,
      lastSyncedAt: data.lastSyncedAt.present
          ? data.lastSyncedAt.value
          : this.lastSyncedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TrackItem(')
          ..write('id: $id, ')
          ..write('comicId: $comicId, ')
          ..write('trackerId: $trackerId, ')
          ..write('remoteId: $remoteId, ')
          ..write('remoteTitle: $remoteTitle, ')
          ..write('remoteCover: $remoteCover, ')
          ..write('remoteUrl: $remoteUrl, ')
          ..write('status: $status, ')
          ..write('progress: $progress, ')
          ..write('remoteTotal: $remoteTotal, ')
          ..write('score: $score, ')
          ..write('autoSync: $autoSync, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    comicId,
    trackerId,
    remoteId,
    remoteTitle,
    remoteCover,
    remoteUrl,
    status,
    progress,
    remoteTotal,
    score,
    autoSync,
    lastSyncedAt,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrackItem &&
          other.id == this.id &&
          other.comicId == this.comicId &&
          other.trackerId == this.trackerId &&
          other.remoteId == this.remoteId &&
          other.remoteTitle == this.remoteTitle &&
          other.remoteCover == this.remoteCover &&
          other.remoteUrl == this.remoteUrl &&
          other.status == this.status &&
          other.progress == this.progress &&
          other.remoteTotal == this.remoteTotal &&
          other.score == this.score &&
          other.autoSync == this.autoSync &&
          other.lastSyncedAt == this.lastSyncedAt &&
          other.createdAt == this.createdAt);
}

class TrackItemsCompanion extends UpdateCompanion<TrackItem> {
  final Value<int> id;
  final Value<String?> comicId;
  final Value<String> trackerId;
  final Value<String> remoteId;
  final Value<String> remoteTitle;
  final Value<String?> remoteCover;
  final Value<String?> remoteUrl;
  final Value<int> status;
  final Value<double> progress;
  final Value<int?> remoteTotal;
  final Value<int?> score;
  final Value<bool> autoSync;
  final Value<DateTime?> lastSyncedAt;
  final Value<DateTime> createdAt;
  const TrackItemsCompanion({
    this.id = const Value.absent(),
    this.comicId = const Value.absent(),
    this.trackerId = const Value.absent(),
    this.remoteId = const Value.absent(),
    this.remoteTitle = const Value.absent(),
    this.remoteCover = const Value.absent(),
    this.remoteUrl = const Value.absent(),
    this.status = const Value.absent(),
    this.progress = const Value.absent(),
    this.remoteTotal = const Value.absent(),
    this.score = const Value.absent(),
    this.autoSync = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  TrackItemsCompanion.insert({
    this.id = const Value.absent(),
    this.comicId = const Value.absent(),
    required String trackerId,
    required String remoteId,
    required String remoteTitle,
    this.remoteCover = const Value.absent(),
    this.remoteUrl = const Value.absent(),
    this.status = const Value.absent(),
    this.progress = const Value.absent(),
    this.remoteTotal = const Value.absent(),
    this.score = const Value.absent(),
    this.autoSync = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    required DateTime createdAt,
  }) : trackerId = Value(trackerId),
       remoteId = Value(remoteId),
       remoteTitle = Value(remoteTitle),
       createdAt = Value(createdAt);
  static Insertable<TrackItem> custom({
    Expression<int>? id,
    Expression<String>? comicId,
    Expression<String>? trackerId,
    Expression<String>? remoteId,
    Expression<String>? remoteTitle,
    Expression<String>? remoteCover,
    Expression<String>? remoteUrl,
    Expression<int>? status,
    Expression<double>? progress,
    Expression<int>? remoteTotal,
    Expression<int>? score,
    Expression<bool>? autoSync,
    Expression<DateTime>? lastSyncedAt,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (comicId != null) 'comic_id': comicId,
      if (trackerId != null) 'tracker_id': trackerId,
      if (remoteId != null) 'remote_id': remoteId,
      if (remoteTitle != null) 'remote_title': remoteTitle,
      if (remoteCover != null) 'remote_cover': remoteCover,
      if (remoteUrl != null) 'remote_url': remoteUrl,
      if (status != null) 'status': status,
      if (progress != null) 'progress': progress,
      if (remoteTotal != null) 'remote_total': remoteTotal,
      if (score != null) 'score': score,
      if (autoSync != null) 'auto_sync': autoSync,
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  TrackItemsCompanion copyWith({
    Value<int>? id,
    Value<String?>? comicId,
    Value<String>? trackerId,
    Value<String>? remoteId,
    Value<String>? remoteTitle,
    Value<String?>? remoteCover,
    Value<String?>? remoteUrl,
    Value<int>? status,
    Value<double>? progress,
    Value<int?>? remoteTotal,
    Value<int?>? score,
    Value<bool>? autoSync,
    Value<DateTime?>? lastSyncedAt,
    Value<DateTime>? createdAt,
  }) {
    return TrackItemsCompanion(
      id: id ?? this.id,
      comicId: comicId ?? this.comicId,
      trackerId: trackerId ?? this.trackerId,
      remoteId: remoteId ?? this.remoteId,
      remoteTitle: remoteTitle ?? this.remoteTitle,
      remoteCover: remoteCover ?? this.remoteCover,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      remoteTotal: remoteTotal ?? this.remoteTotal,
      score: score ?? this.score,
      autoSync: autoSync ?? this.autoSync,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (trackerId.present) {
      map['tracker_id'] = Variable<String>(trackerId.value);
    }
    if (remoteId.present) {
      map['remote_id'] = Variable<String>(remoteId.value);
    }
    if (remoteTitle.present) {
      map['remote_title'] = Variable<String>(remoteTitle.value);
    }
    if (remoteCover.present) {
      map['remote_cover'] = Variable<String>(remoteCover.value);
    }
    if (remoteUrl.present) {
      map['remote_url'] = Variable<String>(remoteUrl.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (progress.present) {
      map['progress'] = Variable<double>(progress.value);
    }
    if (remoteTotal.present) {
      map['remote_total'] = Variable<int>(remoteTotal.value);
    }
    if (score.present) {
      map['score'] = Variable<int>(score.value);
    }
    if (autoSync.present) {
      map['auto_sync'] = Variable<bool>(autoSync.value);
    }
    if (lastSyncedAt.present) {
      map['last_synced_at'] = Variable<DateTime>(lastSyncedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TrackItemsCompanion(')
          ..write('id: $id, ')
          ..write('comicId: $comicId, ')
          ..write('trackerId: $trackerId, ')
          ..write('remoteId: $remoteId, ')
          ..write('remoteTitle: $remoteTitle, ')
          ..write('remoteCover: $remoteCover, ')
          ..write('remoteUrl: $remoteUrl, ')
          ..write('status: $status, ')
          ..write('progress: $progress, ')
          ..write('remoteTotal: $remoteTotal, ')
          ..write('score: $score, ')
          ..write('autoSync: $autoSync, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $InstalledSourcesTable extends InstalledSources
    with TableInfo<$InstalledSourcesTable, InstalledSource> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $InstalledSourcesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<String> version = GeneratedColumn<String>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _isBuiltinMeta = const VerificationMeta(
    'isBuiltin',
  );
  @override
  late final GeneratedColumn<bool> isBuiltin = GeneratedColumn<bool>(
    'is_builtin',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_builtin" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _entryPathMeta = const VerificationMeta(
    'entryPath',
  );
  @override
  late final GeneratedColumn<String> entryPath = GeneratedColumn<String>(
    'entry_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _manifestMeta = const VerificationMeta(
    'manifest',
  );
  @override
  late final GeneratedColumn<String> manifest = GeneratedColumn<String>(
    'manifest',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _installedAtMeta = const VerificationMeta(
    'installedAt',
  );
  @override
  late final GeneratedColumn<DateTime> installedAt = GeneratedColumn<DateTime>(
    'installed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    version,
    enabled,
    isBuiltin,
    sortOrder,
    entryPath,
    manifest,
    installedAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'installed_sources';
  @override
  VerificationContext validateIntegrity(
    Insertable<InstalledSource> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('is_builtin')) {
      context.handle(
        _isBuiltinMeta,
        isBuiltin.isAcceptableOrUnknown(data['is_builtin']!, _isBuiltinMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('entry_path')) {
      context.handle(
        _entryPathMeta,
        entryPath.isAcceptableOrUnknown(data['entry_path']!, _entryPathMeta),
      );
    } else if (isInserting) {
      context.missing(_entryPathMeta);
    }
    if (data.containsKey('manifest')) {
      context.handle(
        _manifestMeta,
        manifest.isAcceptableOrUnknown(data['manifest']!, _manifestMeta),
      );
    } else if (isInserting) {
      context.missing(_manifestMeta);
    }
    if (data.containsKey('installed_at')) {
      context.handle(
        _installedAtMeta,
        installedAt.isAcceptableOrUnknown(
          data['installed_at']!,
          _installedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_installedAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  InstalledSource map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return InstalledSource(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      isBuiltin: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_builtin'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      entryPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_path'],
      )!,
      manifest: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}manifest'],
      )!,
      installedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}installed_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $InstalledSourcesTable createAlias(String alias) {
    return $InstalledSourcesTable(attachedDatabase, alias);
  }
}

class InstalledSource extends DataClass implements Insertable<InstalledSource> {
  final String id;
  final String name;

  /// manifest 里声明的版本号。
  final String version;
  final bool enabled;
  final bool isBuiltin;
  final int sortOrder;

  /// 入口脚本 main.js 的绝对路径。
  final String entryPath;

  /// manifest 的原始 JSON，调试和升级时会用到。
  final String manifest;
  final DateTime installedAt;
  final DateTime updatedAt;
  const InstalledSource({
    required this.id,
    required this.name,
    required this.version,
    required this.enabled,
    required this.isBuiltin,
    required this.sortOrder,
    required this.entryPath,
    required this.manifest,
    required this.installedAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['version'] = Variable<String>(version);
    map['enabled'] = Variable<bool>(enabled);
    map['is_builtin'] = Variable<bool>(isBuiltin);
    map['sort_order'] = Variable<int>(sortOrder);
    map['entry_path'] = Variable<String>(entryPath);
    map['manifest'] = Variable<String>(manifest);
    map['installed_at'] = Variable<DateTime>(installedAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  InstalledSourcesCompanion toCompanion(bool nullToAbsent) {
    return InstalledSourcesCompanion(
      id: Value(id),
      name: Value(name),
      version: Value(version),
      enabled: Value(enabled),
      isBuiltin: Value(isBuiltin),
      sortOrder: Value(sortOrder),
      entryPath: Value(entryPath),
      manifest: Value(manifest),
      installedAt: Value(installedAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory InstalledSource.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return InstalledSource(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      version: serializer.fromJson<String>(json['version']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      isBuiltin: serializer.fromJson<bool>(json['isBuiltin']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      entryPath: serializer.fromJson<String>(json['entryPath']),
      manifest: serializer.fromJson<String>(json['manifest']),
      installedAt: serializer.fromJson<DateTime>(json['installedAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'version': serializer.toJson<String>(version),
      'enabled': serializer.toJson<bool>(enabled),
      'isBuiltin': serializer.toJson<bool>(isBuiltin),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'entryPath': serializer.toJson<String>(entryPath),
      'manifest': serializer.toJson<String>(manifest),
      'installedAt': serializer.toJson<DateTime>(installedAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  InstalledSource copyWith({
    String? id,
    String? name,
    String? version,
    bool? enabled,
    bool? isBuiltin,
    int? sortOrder,
    String? entryPath,
    String? manifest,
    DateTime? installedAt,
    DateTime? updatedAt,
  }) => InstalledSource(
    id: id ?? this.id,
    name: name ?? this.name,
    version: version ?? this.version,
    enabled: enabled ?? this.enabled,
    isBuiltin: isBuiltin ?? this.isBuiltin,
    sortOrder: sortOrder ?? this.sortOrder,
    entryPath: entryPath ?? this.entryPath,
    manifest: manifest ?? this.manifest,
    installedAt: installedAt ?? this.installedAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  InstalledSource copyWithCompanion(InstalledSourcesCompanion data) {
    return InstalledSource(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      version: data.version.present ? data.version.value : this.version,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      isBuiltin: data.isBuiltin.present ? data.isBuiltin.value : this.isBuiltin,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      entryPath: data.entryPath.present ? data.entryPath.value : this.entryPath,
      manifest: data.manifest.present ? data.manifest.value : this.manifest,
      installedAt: data.installedAt.present
          ? data.installedAt.value
          : this.installedAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('InstalledSource(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('enabled: $enabled, ')
          ..write('isBuiltin: $isBuiltin, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('entryPath: $entryPath, ')
          ..write('manifest: $manifest, ')
          ..write('installedAt: $installedAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    version,
    enabled,
    isBuiltin,
    sortOrder,
    entryPath,
    manifest,
    installedAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InstalledSource &&
          other.id == this.id &&
          other.name == this.name &&
          other.version == this.version &&
          other.enabled == this.enabled &&
          other.isBuiltin == this.isBuiltin &&
          other.sortOrder == this.sortOrder &&
          other.entryPath == this.entryPath &&
          other.manifest == this.manifest &&
          other.installedAt == this.installedAt &&
          other.updatedAt == this.updatedAt);
}

class InstalledSourcesCompanion extends UpdateCompanion<InstalledSource> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> version;
  final Value<bool> enabled;
  final Value<bool> isBuiltin;
  final Value<int> sortOrder;
  final Value<String> entryPath;
  final Value<String> manifest;
  final Value<DateTime> installedAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const InstalledSourcesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.version = const Value.absent(),
    this.enabled = const Value.absent(),
    this.isBuiltin = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.entryPath = const Value.absent(),
    this.manifest = const Value.absent(),
    this.installedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  InstalledSourcesCompanion.insert({
    required String id,
    required String name,
    required String version,
    this.enabled = const Value.absent(),
    this.isBuiltin = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required String entryPath,
    required String manifest,
    required DateTime installedAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       version = Value(version),
       entryPath = Value(entryPath),
       manifest = Value(manifest),
       installedAt = Value(installedAt),
       updatedAt = Value(updatedAt);
  static Insertable<InstalledSource> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? version,
    Expression<bool>? enabled,
    Expression<bool>? isBuiltin,
    Expression<int>? sortOrder,
    Expression<String>? entryPath,
    Expression<String>? manifest,
    Expression<DateTime>? installedAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (version != null) 'version': version,
      if (enabled != null) 'enabled': enabled,
      if (isBuiltin != null) 'is_builtin': isBuiltin,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (entryPath != null) 'entry_path': entryPath,
      if (manifest != null) 'manifest': manifest,
      if (installedAt != null) 'installed_at': installedAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  InstalledSourcesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? version,
    Value<bool>? enabled,
    Value<bool>? isBuiltin,
    Value<int>? sortOrder,
    Value<String>? entryPath,
    Value<String>? manifest,
    Value<DateTime>? installedAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return InstalledSourcesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      version: version ?? this.version,
      enabled: enabled ?? this.enabled,
      isBuiltin: isBuiltin ?? this.isBuiltin,
      sortOrder: sortOrder ?? this.sortOrder,
      entryPath: entryPath ?? this.entryPath,
      manifest: manifest ?? this.manifest,
      installedAt: installedAt ?? this.installedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (version.present) {
      map['version'] = Variable<String>(version.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (isBuiltin.present) {
      map['is_builtin'] = Variable<bool>(isBuiltin.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (entryPath.present) {
      map['entry_path'] = Variable<String>(entryPath.value);
    }
    if (manifest.present) {
      map['manifest'] = Variable<String>(manifest.value);
    }
    if (installedAt.present) {
      map['installed_at'] = Variable<DateTime>(installedAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('InstalledSourcesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('enabled: $enabled, ')
          ..write('isBuiltin: $isBuiltin, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('entryPath: $entryPath, ')
          ..write('manifest: $manifest, ')
          ..write('installedAt: $installedAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SourceKvTable extends SourceKv
    with TableInfo<$SourceKvTable, SourceKvData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SourceKvTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [sourceId, key, value, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'source_kv';
  @override
  VerificationContext validateIntegrity(
    Insertable<SourceKvData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sourceId, key};
  @override
  SourceKvData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SourceKvData(
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SourceKvTable createAlias(String alias) {
    return $SourceKvTable(attachedDatabase, alias);
  }
}

class SourceKvData extends DataClass implements Insertable<SourceKvData> {
  final String sourceId;
  final String key;
  final String value;
  final DateTime updatedAt;
  const SourceKvData({
    required this.sourceId,
    required this.key,
    required this.value,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['source_id'] = Variable<String>(sourceId);
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  SourceKvCompanion toCompanion(bool nullToAbsent) {
    return SourceKvCompanion(
      sourceId: Value(sourceId),
      key: Value(key),
      value: Value(value),
      updatedAt: Value(updatedAt),
    );
  }

  factory SourceKvData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SourceKvData(
      sourceId: serializer.fromJson<String>(json['sourceId']),
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'sourceId': serializer.toJson<String>(sourceId),
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  SourceKvData copyWith({
    String? sourceId,
    String? key,
    String? value,
    DateTime? updatedAt,
  }) => SourceKvData(
    sourceId: sourceId ?? this.sourceId,
    key: key ?? this.key,
    value: value ?? this.value,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SourceKvData copyWithCompanion(SourceKvCompanion data) {
    return SourceKvData(
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SourceKvData(')
          ..write('sourceId: $sourceId, ')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(sourceId, key, value, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SourceKvData &&
          other.sourceId == this.sourceId &&
          other.key == this.key &&
          other.value == this.value &&
          other.updatedAt == this.updatedAt);
}

class SourceKvCompanion extends UpdateCompanion<SourceKvData> {
  final Value<String> sourceId;
  final Value<String> key;
  final Value<String> value;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const SourceKvCompanion({
    this.sourceId = const Value.absent(),
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SourceKvCompanion.insert({
    required String sourceId,
    required String key,
    required String value,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : sourceId = Value(sourceId),
       key = Value(key),
       value = Value(value),
       updatedAt = Value(updatedAt);
  static Insertable<SourceKvData> custom({
    Expression<String>? sourceId,
    Expression<String>? key,
    Expression<String>? value,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (sourceId != null) 'source_id': sourceId,
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SourceKvCompanion copyWith({
    Value<String>? sourceId,
    Value<String>? key,
    Value<String>? value,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return SourceKvCompanion(
      sourceId: sourceId ?? this.sourceId,
      key: key ?? this.key,
      value: value ?? this.value,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SourceKvCompanion(')
          ..write('sourceId: $sourceId, ')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ComicDetailsCacheTable extends ComicDetailsCache
    with TableInfo<$ComicDetailsCacheTable, ComicDetailsCacheData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ComicDetailsCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dataMeta = const VerificationMeta('data');
  @override
  late final GeneratedColumn<String> data = GeneratedColumn<String>(
    'data',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [comicId, data, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'comic_details_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<ComicDetailsCacheData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('data')) {
      context.handle(
        _dataMeta,
        this.data.isAcceptableOrUnknown(data['data']!, _dataMeta),
      );
    } else if (isInserting) {
      context.missing(_dataMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {comicId};
  @override
  ComicDetailsCacheData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ComicDetailsCacheData(
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      data: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}data'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ComicDetailsCacheTable createAlias(String alias) {
    return $ComicDetailsCacheTable(attachedDatabase, alias);
  }
}

class ComicDetailsCacheData extends DataClass
    implements Insertable<ComicDetailsCacheData> {
  final String comicId;
  final String data;
  final DateTime updatedAt;
  const ComicDetailsCacheData({
    required this.comicId,
    required this.data,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['comic_id'] = Variable<String>(comicId);
    map['data'] = Variable<String>(data);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ComicDetailsCacheCompanion toCompanion(bool nullToAbsent) {
    return ComicDetailsCacheCompanion(
      comicId: Value(comicId),
      data: Value(data),
      updatedAt: Value(updatedAt),
    );
  }

  factory ComicDetailsCacheData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ComicDetailsCacheData(
      comicId: serializer.fromJson<String>(json['comicId']),
      data: serializer.fromJson<String>(json['data']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'comicId': serializer.toJson<String>(comicId),
      'data': serializer.toJson<String>(data),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ComicDetailsCacheData copyWith({
    String? comicId,
    String? data,
    DateTime? updatedAt,
  }) => ComicDetailsCacheData(
    comicId: comicId ?? this.comicId,
    data: data ?? this.data,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ComicDetailsCacheData copyWithCompanion(ComicDetailsCacheCompanion data) {
    return ComicDetailsCacheData(
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      data: data.data.present ? data.data.value : this.data,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ComicDetailsCacheData(')
          ..write('comicId: $comicId, ')
          ..write('data: $data, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(comicId, data, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ComicDetailsCacheData &&
          other.comicId == this.comicId &&
          other.data == this.data &&
          other.updatedAt == this.updatedAt);
}

class ComicDetailsCacheCompanion
    extends UpdateCompanion<ComicDetailsCacheData> {
  final Value<String> comicId;
  final Value<String> data;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ComicDetailsCacheCompanion({
    this.comicId = const Value.absent(),
    this.data = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ComicDetailsCacheCompanion.insert({
    required String comicId,
    required String data,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : comicId = Value(comicId),
       data = Value(data),
       updatedAt = Value(updatedAt);
  static Insertable<ComicDetailsCacheData> custom({
    Expression<String>? comicId,
    Expression<String>? data,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (comicId != null) 'comic_id': comicId,
      if (data != null) 'data': data,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ComicDetailsCacheCompanion copyWith({
    Value<String>? comicId,
    Value<String>? data,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ComicDetailsCacheCompanion(
      comicId: comicId ?? this.comicId,
      data: data ?? this.data,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (data.present) {
      map['data'] = Variable<String>(data.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ComicDetailsCacheCompanion(')
          ..write('comicId: $comicId, ')
          ..write('data: $data, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UpdateEntriesTable extends UpdateEntries
    with TableInfo<$UpdateEntriesTable, UpdateEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UpdateEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<String> chapterId = GeneratedColumn<String>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicIdMeta = const VerificationMeta(
    'comicId',
  );
  @override
  late final GeneratedColumn<String> comicId = GeneratedColumn<String>(
    'comic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _comicTitleMeta = const VerificationMeta(
    'comicTitle',
  );
  @override
  late final GeneratedColumn<String> comicTitle = GeneratedColumn<String>(
    'comic_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterNameMeta = const VerificationMeta(
    'chapterName',
  );
  @override
  late final GeneratedColumn<String> chapterName = GeneratedColumn<String>(
    'chapter_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta(
    'fetchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> fetchedAt = GeneratedColumn<DateTime>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenMeta = const VerificationMeta('seen');
  @override
  late final GeneratedColumn<bool> seen = GeneratedColumn<bool>(
    'seen',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("seen" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    chapterId,
    comicId,
    comicTitle,
    chapterName,
    cover,
    fetchedAt,
    seen,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'update_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<UpdateEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('comic_id')) {
      context.handle(
        _comicIdMeta,
        comicId.isAcceptableOrUnknown(data['comic_id']!, _comicIdMeta),
      );
    } else if (isInserting) {
      context.missing(_comicIdMeta);
    }
    if (data.containsKey('comic_title')) {
      context.handle(
        _comicTitleMeta,
        comicTitle.isAcceptableOrUnknown(data['comic_title']!, _comicTitleMeta),
      );
    } else if (isInserting) {
      context.missing(_comicTitleMeta);
    }
    if (data.containsKey('chapter_name')) {
      context.handle(
        _chapterNameMeta,
        chapterName.isAcceptableOrUnknown(
          data['chapter_name']!,
          _chapterNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_chapterNameMeta);
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('fetched_at')) {
      context.handle(
        _fetchedAtMeta,
        fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    if (data.containsKey('seen')) {
      context.handle(
        _seenMeta,
        seen.isAcceptableOrUnknown(data['seen']!, _seenMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {chapterId};
  @override
  UpdateEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UpdateEntry(
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_id'],
      )!,
      comicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_id'],
      )!,
      comicTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}comic_title'],
      )!,
      chapterName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_name'],
      )!,
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      ),
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}fetched_at'],
      )!,
      seen: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}seen'],
      )!,
    );
  }

  @override
  $UpdateEntriesTable createAlias(String alias) {
    return $UpdateEntriesTable(attachedDatabase, alias);
  }
}

class UpdateEntry extends DataClass implements Insertable<UpdateEntry> {
  final String chapterId;
  final String comicId;
  final String comicTitle;
  final String chapterName;
  final String? cover;
  final DateTime fetchedAt;
  final bool seen;
  const UpdateEntry({
    required this.chapterId,
    required this.comicId,
    required this.comicTitle,
    required this.chapterName,
    this.cover,
    required this.fetchedAt,
    required this.seen,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['chapter_id'] = Variable<String>(chapterId);
    map['comic_id'] = Variable<String>(comicId);
    map['comic_title'] = Variable<String>(comicTitle);
    map['chapter_name'] = Variable<String>(chapterName);
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    map['fetched_at'] = Variable<DateTime>(fetchedAt);
    map['seen'] = Variable<bool>(seen);
    return map;
  }

  UpdateEntriesCompanion toCompanion(bool nullToAbsent) {
    return UpdateEntriesCompanion(
      chapterId: Value(chapterId),
      comicId: Value(comicId),
      comicTitle: Value(comicTitle),
      chapterName: Value(chapterName),
      cover: cover == null && nullToAbsent
          ? const Value.absent()
          : Value(cover),
      fetchedAt: Value(fetchedAt),
      seen: Value(seen),
    );
  }

  factory UpdateEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UpdateEntry(
      chapterId: serializer.fromJson<String>(json['chapterId']),
      comicId: serializer.fromJson<String>(json['comicId']),
      comicTitle: serializer.fromJson<String>(json['comicTitle']),
      chapterName: serializer.fromJson<String>(json['chapterName']),
      cover: serializer.fromJson<String?>(json['cover']),
      fetchedAt: serializer.fromJson<DateTime>(json['fetchedAt']),
      seen: serializer.fromJson<bool>(json['seen']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'chapterId': serializer.toJson<String>(chapterId),
      'comicId': serializer.toJson<String>(comicId),
      'comicTitle': serializer.toJson<String>(comicTitle),
      'chapterName': serializer.toJson<String>(chapterName),
      'cover': serializer.toJson<String?>(cover),
      'fetchedAt': serializer.toJson<DateTime>(fetchedAt),
      'seen': serializer.toJson<bool>(seen),
    };
  }

  UpdateEntry copyWith({
    String? chapterId,
    String? comicId,
    String? comicTitle,
    String? chapterName,
    Value<String?> cover = const Value.absent(),
    DateTime? fetchedAt,
    bool? seen,
  }) => UpdateEntry(
    chapterId: chapterId ?? this.chapterId,
    comicId: comicId ?? this.comicId,
    comicTitle: comicTitle ?? this.comicTitle,
    chapterName: chapterName ?? this.chapterName,
    cover: cover.present ? cover.value : this.cover,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    seen: seen ?? this.seen,
  );
  UpdateEntry copyWithCompanion(UpdateEntriesCompanion data) {
    return UpdateEntry(
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      comicId: data.comicId.present ? data.comicId.value : this.comicId,
      comicTitle: data.comicTitle.present
          ? data.comicTitle.value
          : this.comicTitle,
      chapterName: data.chapterName.present
          ? data.chapterName.value
          : this.chapterName,
      cover: data.cover.present ? data.cover.value : this.cover,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
      seen: data.seen.present ? data.seen.value : this.seen,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UpdateEntry(')
          ..write('chapterId: $chapterId, ')
          ..write('comicId: $comicId, ')
          ..write('comicTitle: $comicTitle, ')
          ..write('chapterName: $chapterName, ')
          ..write('cover: $cover, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('seen: $seen')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    chapterId,
    comicId,
    comicTitle,
    chapterName,
    cover,
    fetchedAt,
    seen,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UpdateEntry &&
          other.chapterId == this.chapterId &&
          other.comicId == this.comicId &&
          other.comicTitle == this.comicTitle &&
          other.chapterName == this.chapterName &&
          other.cover == this.cover &&
          other.fetchedAt == this.fetchedAt &&
          other.seen == this.seen);
}

class UpdateEntriesCompanion extends UpdateCompanion<UpdateEntry> {
  final Value<String> chapterId;
  final Value<String> comicId;
  final Value<String> comicTitle;
  final Value<String> chapterName;
  final Value<String?> cover;
  final Value<DateTime> fetchedAt;
  final Value<bool> seen;
  final Value<int> rowid;
  const UpdateEntriesCompanion({
    this.chapterId = const Value.absent(),
    this.comicId = const Value.absent(),
    this.comicTitle = const Value.absent(),
    this.chapterName = const Value.absent(),
    this.cover = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.seen = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UpdateEntriesCompanion.insert({
    required String chapterId,
    required String comicId,
    required String comicTitle,
    required String chapterName,
    this.cover = const Value.absent(),
    required DateTime fetchedAt,
    this.seen = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : chapterId = Value(chapterId),
       comicId = Value(comicId),
       comicTitle = Value(comicTitle),
       chapterName = Value(chapterName),
       fetchedAt = Value(fetchedAt);
  static Insertable<UpdateEntry> custom({
    Expression<String>? chapterId,
    Expression<String>? comicId,
    Expression<String>? comicTitle,
    Expression<String>? chapterName,
    Expression<String>? cover,
    Expression<DateTime>? fetchedAt,
    Expression<bool>? seen,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (chapterId != null) 'chapter_id': chapterId,
      if (comicId != null) 'comic_id': comicId,
      if (comicTitle != null) 'comic_title': comicTitle,
      if (chapterName != null) 'chapter_name': chapterName,
      if (cover != null) 'cover': cover,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (seen != null) 'seen': seen,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UpdateEntriesCompanion copyWith({
    Value<String>? chapterId,
    Value<String>? comicId,
    Value<String>? comicTitle,
    Value<String>? chapterName,
    Value<String?>? cover,
    Value<DateTime>? fetchedAt,
    Value<bool>? seen,
    Value<int>? rowid,
  }) {
    return UpdateEntriesCompanion(
      chapterId: chapterId ?? this.chapterId,
      comicId: comicId ?? this.comicId,
      comicTitle: comicTitle ?? this.comicTitle,
      chapterName: chapterName ?? this.chapterName,
      cover: cover ?? this.cover,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      seen: seen ?? this.seen,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (chapterId.present) {
      map['chapter_id'] = Variable<String>(chapterId.value);
    }
    if (comicId.present) {
      map['comic_id'] = Variable<String>(comicId.value);
    }
    if (comicTitle.present) {
      map['comic_title'] = Variable<String>(comicTitle.value);
    }
    if (chapterName.present) {
      map['chapter_name'] = Variable<String>(chapterName.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt.value);
    }
    if (seen.present) {
      map['seen'] = Variable<bool>(seen.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UpdateEntriesCompanion(')
          ..write('chapterId: $chapterId, ')
          ..write('comicId: $comicId, ')
          ..write('comicTitle: $comicTitle, ')
          ..write('chapterName: $chapterName, ')
          ..write('cover: $cover, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('seen: $seen, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SearchHistoryTable extends SearchHistory
    with TableInfo<$SearchHistoryTable, SearchHistoryData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SearchHistoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _queryMeta = const VerificationMeta('query');
  @override
  late final GeneratedColumn<String> query = GeneratedColumn<String>(
    'query',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _searchedAtMeta = const VerificationMeta(
    'searchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> searchedAt = GeneratedColumn<DateTime>(
    'searched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [query, searchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'search_history';
  @override
  VerificationContext validateIntegrity(
    Insertable<SearchHistoryData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('query')) {
      context.handle(
        _queryMeta,
        query.isAcceptableOrUnknown(data['query']!, _queryMeta),
      );
    } else if (isInserting) {
      context.missing(_queryMeta);
    }
    if (data.containsKey('searched_at')) {
      context.handle(
        _searchedAtMeta,
        searchedAt.isAcceptableOrUnknown(data['searched_at']!, _searchedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_searchedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {query};
  @override
  SearchHistoryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SearchHistoryData(
      query: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}query'],
      )!,
      searchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}searched_at'],
      )!,
    );
  }

  @override
  $SearchHistoryTable createAlias(String alias) {
    return $SearchHistoryTable(attachedDatabase, alias);
  }
}

class SearchHistoryData extends DataClass
    implements Insertable<SearchHistoryData> {
  final String query;
  final DateTime searchedAt;
  const SearchHistoryData({required this.query, required this.searchedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['query'] = Variable<String>(query);
    map['searched_at'] = Variable<DateTime>(searchedAt);
    return map;
  }

  SearchHistoryCompanion toCompanion(bool nullToAbsent) {
    return SearchHistoryCompanion(
      query: Value(query),
      searchedAt: Value(searchedAt),
    );
  }

  factory SearchHistoryData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SearchHistoryData(
      query: serializer.fromJson<String>(json['query']),
      searchedAt: serializer.fromJson<DateTime>(json['searchedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'query': serializer.toJson<String>(query),
      'searchedAt': serializer.toJson<DateTime>(searchedAt),
    };
  }

  SearchHistoryData copyWith({String? query, DateTime? searchedAt}) =>
      SearchHistoryData(
        query: query ?? this.query,
        searchedAt: searchedAt ?? this.searchedAt,
      );
  SearchHistoryData copyWithCompanion(SearchHistoryCompanion data) {
    return SearchHistoryData(
      query: data.query.present ? data.query.value : this.query,
      searchedAt: data.searchedAt.present
          ? data.searchedAt.value
          : this.searchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SearchHistoryData(')
          ..write('query: $query, ')
          ..write('searchedAt: $searchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(query, searchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SearchHistoryData &&
          other.query == this.query &&
          other.searchedAt == this.searchedAt);
}

class SearchHistoryCompanion extends UpdateCompanion<SearchHistoryData> {
  final Value<String> query;
  final Value<DateTime> searchedAt;
  final Value<int> rowid;
  const SearchHistoryCompanion({
    this.query = const Value.absent(),
    this.searchedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SearchHistoryCompanion.insert({
    required String query,
    required DateTime searchedAt,
    this.rowid = const Value.absent(),
  }) : query = Value(query),
       searchedAt = Value(searchedAt);
  static Insertable<SearchHistoryData> custom({
    Expression<String>? query,
    Expression<DateTime>? searchedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (query != null) 'query': query,
      if (searchedAt != null) 'searched_at': searchedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SearchHistoryCompanion copyWith({
    Value<String>? query,
    Value<DateTime>? searchedAt,
    Value<int>? rowid,
  }) {
    return SearchHistoryCompanion(
      query: query ?? this.query,
      searchedAt: searchedAt ?? this.searchedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (query.present) {
      map['query'] = Variable<String>(query.value);
    }
    if (searchedAt.present) {
      map['searched_at'] = Variable<DateTime>(searchedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SearchHistoryCompanion(')
          ..write('query: $query, ')
          ..write('searchedAt: $searchedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDb extends GeneratedDatabase {
  _$AppDb(QueryExecutor e) : super(e);
  $AppDbManager get managers => $AppDbManager(this);
  late final $LibraryComicsTable libraryComics = $LibraryComicsTable(this);
  late final $ChaptersTable chapters = $ChaptersTable(this);
  late final $CollectionsTable collections = $CollectionsTable(this);
  late final $ComicCollectionsTable comicCollections = $ComicCollectionsTable(
    this,
  );
  late final $HistoryEntriesTable historyEntries = $HistoryEntriesTable(this);
  late final $DownloadTasksTable downloadTasks = $DownloadTasksTable(this);
  late final $TrackItemsTable trackItems = $TrackItemsTable(this);
  late final $InstalledSourcesTable installedSources = $InstalledSourcesTable(
    this,
  );
  late final $SourceKvTable sourceKv = $SourceKvTable(this);
  late final $ComicDetailsCacheTable comicDetailsCache =
      $ComicDetailsCacheTable(this);
  late final $UpdateEntriesTable updateEntries = $UpdateEntriesTable(this);
  late final $SearchHistoryTable searchHistory = $SearchHistoryTable(this);
  late final SourceKvDao sourceKvDao = SourceKvDao(this as AppDb);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    libraryComics,
    chapters,
    collections,
    comicCollections,
    historyEntries,
    downloadTasks,
    trackItems,
    installedSources,
    sourceKv,
    comicDetailsCache,
    updateEntries,
    searchHistory,
  ];
}

typedef $$LibraryComicsTableCreateCompanionBuilder =
    LibraryComicsCompanion Function({
      required String id,
      required String sourceId,
      required String comicId,
      required String title,
      Value<String?> cover,
      Value<String?> author,
      Value<String?> description,
      Value<String> status,
      required List<String> tags,
      Value<String?> extra,
      Value<bool> isNsfw,
      Value<bool> favorite,
      required DateTime dateAdded,
      Value<String?> url,
      Value<String?> language,
      Value<String?> readingMode,
      Value<String?> orientation,
      Value<DateTime?> lastReadAt,
      Value<String?> lastReadChapterId,
      Value<String?> lastReadChapterName,
      Value<int> lastReadPage,
      Value<DateTime?> lastUpdatedAt,
      Value<DateTime?> latestChapterAt,
      Value<DateTime?> lastFetchedAt,
      Value<int> totalCount,
      Value<int> unreadCount,
      Value<int> downloadedCount,
      Value<int> rowid,
    });
typedef $$LibraryComicsTableUpdateCompanionBuilder =
    LibraryComicsCompanion Function({
      Value<String> id,
      Value<String> sourceId,
      Value<String> comicId,
      Value<String> title,
      Value<String?> cover,
      Value<String?> author,
      Value<String?> description,
      Value<String> status,
      Value<List<String>> tags,
      Value<String?> extra,
      Value<bool> isNsfw,
      Value<bool> favorite,
      Value<DateTime> dateAdded,
      Value<String?> url,
      Value<String?> language,
      Value<String?> readingMode,
      Value<String?> orientation,
      Value<DateTime?> lastReadAt,
      Value<String?> lastReadChapterId,
      Value<String?> lastReadChapterName,
      Value<int> lastReadPage,
      Value<DateTime?> lastUpdatedAt,
      Value<DateTime?> latestChapterAt,
      Value<DateTime?> lastFetchedAt,
      Value<int> totalCount,
      Value<int> unreadCount,
      Value<int> downloadedCount,
      Value<int> rowid,
    });

class $$LibraryComicsTableFilterComposer
    extends Composer<_$AppDb, $LibraryComicsTable> {
  $$LibraryComicsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String> get tags =>
      $composableBuilder(
        column: $table.tags,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isNsfw => $composableBuilder(
    column: $table.isNsfw,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get dateAdded => $composableBuilder(
    column: $table.dateAdded,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastReadChapterId => $composableBuilder(
    column: $table.lastReadChapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastReadChapterName => $composableBuilder(
    column: $table.lastReadChapterName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReadPage => $composableBuilder(
    column: $table.lastReadPage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastUpdatedAt => $composableBuilder(
    column: $table.lastUpdatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastFetchedAt => $composableBuilder(
    column: $table.lastFetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalCount => $composableBuilder(
    column: $table.totalCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unreadCount => $composableBuilder(
    column: $table.unreadCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get downloadedCount => $composableBuilder(
    column: $table.downloadedCount,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LibraryComicsTableOrderingComposer
    extends Composer<_$AppDb, $LibraryComicsTable> {
  $$LibraryComicsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isNsfw => $composableBuilder(
    column: $table.isNsfw,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get dateAdded => $composableBuilder(
    column: $table.dateAdded,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastReadChapterId => $composableBuilder(
    column: $table.lastReadChapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastReadChapterName => $composableBuilder(
    column: $table.lastReadChapterName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReadPage => $composableBuilder(
    column: $table.lastReadPage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastUpdatedAt => $composableBuilder(
    column: $table.lastUpdatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastFetchedAt => $composableBuilder(
    column: $table.lastFetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalCount => $composableBuilder(
    column: $table.totalCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unreadCount => $composableBuilder(
    column: $table.unreadCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadedCount => $composableBuilder(
    column: $table.downloadedCount,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LibraryComicsTableAnnotationComposer
    extends Composer<_$AppDb, $LibraryComicsTable> {
  $$LibraryComicsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get extra =>
      $composableBuilder(column: $table.extra, builder: (column) => column);

  GeneratedColumn<bool> get isNsfw =>
      $composableBuilder(column: $table.isNsfw, builder: (column) => column);

  GeneratedColumn<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<DateTime> get dateAdded =>
      $composableBuilder(column: $table.dateAdded, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get orientation => $composableBuilder(
    column: $table.orientation,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastReadChapterId => $composableBuilder(
    column: $table.lastReadChapterId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastReadChapterName => $composableBuilder(
    column: $table.lastReadChapterName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReadPage => $composableBuilder(
    column: $table.lastReadPage,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastUpdatedAt => $composableBuilder(
    column: $table.lastUpdatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastFetchedAt => $composableBuilder(
    column: $table.lastFetchedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalCount => $composableBuilder(
    column: $table.totalCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get unreadCount => $composableBuilder(
    column: $table.unreadCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get downloadedCount => $composableBuilder(
    column: $table.downloadedCount,
    builder: (column) => column,
  );
}

class $$LibraryComicsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $LibraryComicsTable,
          LibraryComic,
          $$LibraryComicsTableFilterComposer,
          $$LibraryComicsTableOrderingComposer,
          $$LibraryComicsTableAnnotationComposer,
          $$LibraryComicsTableCreateCompanionBuilder,
          $$LibraryComicsTableUpdateCompanionBuilder,
          (
            LibraryComic,
            BaseReferences<_$AppDb, $LibraryComicsTable, LibraryComic>,
          ),
          LibraryComic,
          PrefetchHooks Function()
        > {
  $$LibraryComicsTableTableManager(_$AppDb db, $LibraryComicsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LibraryComicsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LibraryComicsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LibraryComicsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> comicId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<List<String>> tags = const Value.absent(),
                Value<String?> extra = const Value.absent(),
                Value<bool> isNsfw = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<DateTime> dateAdded = const Value.absent(),
                Value<String?> url = const Value.absent(),
                Value<String?> language = const Value.absent(),
                Value<String?> readingMode = const Value.absent(),
                Value<String?> orientation = const Value.absent(),
                Value<DateTime?> lastReadAt = const Value.absent(),
                Value<String?> lastReadChapterId = const Value.absent(),
                Value<String?> lastReadChapterName = const Value.absent(),
                Value<int> lastReadPage = const Value.absent(),
                Value<DateTime?> lastUpdatedAt = const Value.absent(),
                Value<DateTime?> latestChapterAt = const Value.absent(),
                Value<DateTime?> lastFetchedAt = const Value.absent(),
                Value<int> totalCount = const Value.absent(),
                Value<int> unreadCount = const Value.absent(),
                Value<int> downloadedCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LibraryComicsCompanion(
                id: id,
                sourceId: sourceId,
                comicId: comicId,
                title: title,
                cover: cover,
                author: author,
                description: description,
                status: status,
                tags: tags,
                extra: extra,
                isNsfw: isNsfw,
                favorite: favorite,
                dateAdded: dateAdded,
                url: url,
                language: language,
                readingMode: readingMode,
                orientation: orientation,
                lastReadAt: lastReadAt,
                lastReadChapterId: lastReadChapterId,
                lastReadChapterName: lastReadChapterName,
                lastReadPage: lastReadPage,
                lastUpdatedAt: lastUpdatedAt,
                latestChapterAt: latestChapterAt,
                lastFetchedAt: lastFetchedAt,
                totalCount: totalCount,
                unreadCount: unreadCount,
                downloadedCount: downloadedCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String sourceId,
                required String comicId,
                required String title,
                Value<String?> cover = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> status = const Value.absent(),
                required List<String> tags,
                Value<String?> extra = const Value.absent(),
                Value<bool> isNsfw = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                required DateTime dateAdded,
                Value<String?> url = const Value.absent(),
                Value<String?> language = const Value.absent(),
                Value<String?> readingMode = const Value.absent(),
                Value<String?> orientation = const Value.absent(),
                Value<DateTime?> lastReadAt = const Value.absent(),
                Value<String?> lastReadChapterId = const Value.absent(),
                Value<String?> lastReadChapterName = const Value.absent(),
                Value<int> lastReadPage = const Value.absent(),
                Value<DateTime?> lastUpdatedAt = const Value.absent(),
                Value<DateTime?> latestChapterAt = const Value.absent(),
                Value<DateTime?> lastFetchedAt = const Value.absent(),
                Value<int> totalCount = const Value.absent(),
                Value<int> unreadCount = const Value.absent(),
                Value<int> downloadedCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LibraryComicsCompanion.insert(
                id: id,
                sourceId: sourceId,
                comicId: comicId,
                title: title,
                cover: cover,
                author: author,
                description: description,
                status: status,
                tags: tags,
                extra: extra,
                isNsfw: isNsfw,
                favorite: favorite,
                dateAdded: dateAdded,
                url: url,
                language: language,
                readingMode: readingMode,
                orientation: orientation,
                lastReadAt: lastReadAt,
                lastReadChapterId: lastReadChapterId,
                lastReadChapterName: lastReadChapterName,
                lastReadPage: lastReadPage,
                lastUpdatedAt: lastUpdatedAt,
                latestChapterAt: latestChapterAt,
                lastFetchedAt: lastFetchedAt,
                totalCount: totalCount,
                unreadCount: unreadCount,
                downloadedCount: downloadedCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LibraryComicsTable, LibraryComic>(table),
                  BaseReferences<_$AppDb, $LibraryComicsTable, LibraryComic>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LibraryComicsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $LibraryComicsTable,
      LibraryComic,
      $$LibraryComicsTableFilterComposer,
      $$LibraryComicsTableOrderingComposer,
      $$LibraryComicsTableAnnotationComposer,
      $$LibraryComicsTableCreateCompanionBuilder,
      $$LibraryComicsTableUpdateCompanionBuilder,
      (
        LibraryComic,
        BaseReferences<_$AppDb, $LibraryComicsTable, LibraryComic>,
      ),
      LibraryComic,
      PrefetchHooks Function()
    >;
typedef $$ChaptersTableCreateCompanionBuilder =
    ChaptersCompanion Function({
      required String id,
      required String comicId,
      required String chapterId,
      required String name,
      Value<String?> volume,
      Value<double?> number,
      required int position,
      Value<String?> scanlator,
      Value<String?> language,
      Value<String?> url,
      Value<int?> pageCount,
      Value<DateTime?> publishedAt,
      Value<DateTime?> readAt,
      Value<int> lastPageRead,
      Value<DateTime?> fetchedAt,
      Value<String?> externalUrl,
      Value<bool> bookmarked,
      Value<String> downloadState,
      Value<String?> extra,
      Value<int> rowid,
    });
typedef $$ChaptersTableUpdateCompanionBuilder =
    ChaptersCompanion Function({
      Value<String> id,
      Value<String> comicId,
      Value<String> chapterId,
      Value<String> name,
      Value<String?> volume,
      Value<double?> number,
      Value<int> position,
      Value<String?> scanlator,
      Value<String?> language,
      Value<String?> url,
      Value<int?> pageCount,
      Value<DateTime?> publishedAt,
      Value<DateTime?> readAt,
      Value<int> lastPageRead,
      Value<DateTime?> fetchedAt,
      Value<String?> externalUrl,
      Value<bool> bookmarked,
      Value<String> downloadState,
      Value<String?> extra,
      Value<int> rowid,
    });

class $$ChaptersTableFilterComposer extends Composer<_$AppDb, $ChaptersTable> {
  $$ChaptersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get volume => $composableBuilder(
    column: $table.volume,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scanlator => $composableBuilder(
    column: $table.scanlator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastPageRead => $composableBuilder(
    column: $table.lastPageRead,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get externalUrl => $composableBuilder(
    column: $table.externalUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get bookmarked => $composableBuilder(
    column: $table.bookmarked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChaptersTableOrderingComposer
    extends Composer<_$AppDb, $ChaptersTable> {
  $$ChaptersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get volume => $composableBuilder(
    column: $table.volume,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scanlator => $composableBuilder(
    column: $table.scanlator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastPageRead => $composableBuilder(
    column: $table.lastPageRead,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get externalUrl => $composableBuilder(
    column: $table.externalUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get bookmarked => $composableBuilder(
    column: $table.bookmarked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChaptersTableAnnotationComposer
    extends Composer<_$AppDb, $ChaptersTable> {
  $$ChaptersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get volume =>
      $composableBuilder(column: $table.volume, builder: (column) => column);

  GeneratedColumn<double> get number =>
      $composableBuilder(column: $table.number, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get scanlator =>
      $composableBuilder(column: $table.scanlator, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<int> get pageCount =>
      $composableBuilder(column: $table.pageCount, builder: (column) => column);

  GeneratedColumn<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get readAt =>
      $composableBuilder(column: $table.readAt, builder: (column) => column);

  GeneratedColumn<int> get lastPageRead => $composableBuilder(
    column: $table.lastPageRead,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  GeneratedColumn<String> get externalUrl => $composableBuilder(
    column: $table.externalUrl,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get bookmarked => $composableBuilder(
    column: $table.bookmarked,
    builder: (column) => column,
  );

  GeneratedColumn<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => column,
  );

  GeneratedColumn<String> get extra =>
      $composableBuilder(column: $table.extra, builder: (column) => column);
}

class $$ChaptersTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ChaptersTable,
          Chapter,
          $$ChaptersTableFilterComposer,
          $$ChaptersTableOrderingComposer,
          $$ChaptersTableAnnotationComposer,
          $$ChaptersTableCreateCompanionBuilder,
          $$ChaptersTableUpdateCompanionBuilder,
          (Chapter, BaseReferences<_$AppDb, $ChaptersTable, Chapter>),
          Chapter,
          PrefetchHooks Function()
        > {
  $$ChaptersTableTableManager(_$AppDb db, $ChaptersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChaptersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> comicId = const Value.absent(),
                Value<String> chapterId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> volume = const Value.absent(),
                Value<double?> number = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String?> scanlator = const Value.absent(),
                Value<String?> language = const Value.absent(),
                Value<String?> url = const Value.absent(),
                Value<int?> pageCount = const Value.absent(),
                Value<DateTime?> publishedAt = const Value.absent(),
                Value<DateTime?> readAt = const Value.absent(),
                Value<int> lastPageRead = const Value.absent(),
                Value<DateTime?> fetchedAt = const Value.absent(),
                Value<String?> externalUrl = const Value.absent(),
                Value<bool> bookmarked = const Value.absent(),
                Value<String> downloadState = const Value.absent(),
                Value<String?> extra = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChaptersCompanion(
                id: id,
                comicId: comicId,
                chapterId: chapterId,
                name: name,
                volume: volume,
                number: number,
                position: position,
                scanlator: scanlator,
                language: language,
                url: url,
                pageCount: pageCount,
                publishedAt: publishedAt,
                readAt: readAt,
                lastPageRead: lastPageRead,
                fetchedAt: fetchedAt,
                externalUrl: externalUrl,
                bookmarked: bookmarked,
                downloadState: downloadState,
                extra: extra,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String comicId,
                required String chapterId,
                required String name,
                Value<String?> volume = const Value.absent(),
                Value<double?> number = const Value.absent(),
                required int position,
                Value<String?> scanlator = const Value.absent(),
                Value<String?> language = const Value.absent(),
                Value<String?> url = const Value.absent(),
                Value<int?> pageCount = const Value.absent(),
                Value<DateTime?> publishedAt = const Value.absent(),
                Value<DateTime?> readAt = const Value.absent(),
                Value<int> lastPageRead = const Value.absent(),
                Value<DateTime?> fetchedAt = const Value.absent(),
                Value<String?> externalUrl = const Value.absent(),
                Value<bool> bookmarked = const Value.absent(),
                Value<String> downloadState = const Value.absent(),
                Value<String?> extra = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChaptersCompanion.insert(
                id: id,
                comicId: comicId,
                chapterId: chapterId,
                name: name,
                volume: volume,
                number: number,
                position: position,
                scanlator: scanlator,
                language: language,
                url: url,
                pageCount: pageCount,
                publishedAt: publishedAt,
                readAt: readAt,
                lastPageRead: lastPageRead,
                fetchedAt: fetchedAt,
                externalUrl: externalUrl,
                bookmarked: bookmarked,
                downloadState: downloadState,
                extra: extra,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChaptersTable, Chapter>(table),
                  BaseReferences<_$AppDb, $ChaptersTable, Chapter>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChaptersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ChaptersTable,
      Chapter,
      $$ChaptersTableFilterComposer,
      $$ChaptersTableOrderingComposer,
      $$ChaptersTableAnnotationComposer,
      $$ChaptersTableCreateCompanionBuilder,
      $$ChaptersTableUpdateCompanionBuilder,
      (Chapter, BaseReferences<_$AppDb, $ChaptersTable, Chapter>),
      Chapter,
      PrefetchHooks Function()
    >;
typedef $$CollectionsTableCreateCompanionBuilder =
    CollectionsCompanion Function({
      Value<int> id,
      required String name,
      Value<int> sortOrder,
      Value<String> sortType,
      Value<bool> sortAscending,
      required DateTime createdAt,
    });
typedef $$CollectionsTableUpdateCompanionBuilder =
    CollectionsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> sortOrder,
      Value<String> sortType,
      Value<bool> sortAscending,
      Value<DateTime> createdAt,
    });

class $$CollectionsTableFilterComposer
    extends Composer<_$AppDb, $CollectionsTable> {
  $$CollectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sortType => $composableBuilder(
    column: $table.sortType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get sortAscending => $composableBuilder(
    column: $table.sortAscending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CollectionsTableOrderingComposer
    extends Composer<_$AppDb, $CollectionsTable> {
  $$CollectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sortType => $composableBuilder(
    column: $table.sortType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get sortAscending => $composableBuilder(
    column: $table.sortAscending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CollectionsTableAnnotationComposer
    extends Composer<_$AppDb, $CollectionsTable> {
  $$CollectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get sortType =>
      $composableBuilder(column: $table.sortType, builder: (column) => column);

  GeneratedColumn<bool> get sortAscending => $composableBuilder(
    column: $table.sortAscending,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$CollectionsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $CollectionsTable,
          Collection,
          $$CollectionsTableFilterComposer,
          $$CollectionsTableOrderingComposer,
          $$CollectionsTableAnnotationComposer,
          $$CollectionsTableCreateCompanionBuilder,
          $$CollectionsTableUpdateCompanionBuilder,
          (Collection, BaseReferences<_$AppDb, $CollectionsTable, Collection>),
          Collection,
          PrefetchHooks Function()
        > {
  $$CollectionsTableTableManager(_$AppDb db, $CollectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CollectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CollectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CollectionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> sortType = const Value.absent(),
                Value<bool> sortAscending = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => CollectionsCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
                sortType: sortType,
                sortAscending: sortAscending,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<int> sortOrder = const Value.absent(),
                Value<String> sortType = const Value.absent(),
                Value<bool> sortAscending = const Value.absent(),
                required DateTime createdAt,
              }) => CollectionsCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
                sortType: sortType,
                sortAscending: sortAscending,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CollectionsTable, Collection>(table),
                  BaseReferences<_$AppDb, $CollectionsTable, Collection>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CollectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $CollectionsTable,
      Collection,
      $$CollectionsTableFilterComposer,
      $$CollectionsTableOrderingComposer,
      $$CollectionsTableAnnotationComposer,
      $$CollectionsTableCreateCompanionBuilder,
      $$CollectionsTableUpdateCompanionBuilder,
      (Collection, BaseReferences<_$AppDb, $CollectionsTable, Collection>),
      Collection,
      PrefetchHooks Function()
    >;
typedef $$ComicCollectionsTableCreateCompanionBuilder =
    ComicCollectionsCompanion Function({
      required String comicId,
      required int collectionId,
      Value<int> rowid,
    });
typedef $$ComicCollectionsTableUpdateCompanionBuilder =
    ComicCollectionsCompanion Function({
      Value<String> comicId,
      Value<int> collectionId,
      Value<int> rowid,
    });

class $$ComicCollectionsTableFilterComposer
    extends Composer<_$AppDb, $ComicCollectionsTable> {
  $$ComicCollectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get collectionId => $composableBuilder(
    column: $table.collectionId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ComicCollectionsTableOrderingComposer
    extends Composer<_$AppDb, $ComicCollectionsTable> {
  $$ComicCollectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get collectionId => $composableBuilder(
    column: $table.collectionId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ComicCollectionsTableAnnotationComposer
    extends Composer<_$AppDb, $ComicCollectionsTable> {
  $$ComicCollectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<int> get collectionId => $composableBuilder(
    column: $table.collectionId,
    builder: (column) => column,
  );
}

class $$ComicCollectionsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ComicCollectionsTable,
          ComicCollection,
          $$ComicCollectionsTableFilterComposer,
          $$ComicCollectionsTableOrderingComposer,
          $$ComicCollectionsTableAnnotationComposer,
          $$ComicCollectionsTableCreateCompanionBuilder,
          $$ComicCollectionsTableUpdateCompanionBuilder,
          (
            ComicCollection,
            BaseReferences<_$AppDb, $ComicCollectionsTable, ComicCollection>,
          ),
          ComicCollection,
          PrefetchHooks Function()
        > {
  $$ComicCollectionsTableTableManager(_$AppDb db, $ComicCollectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ComicCollectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ComicCollectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ComicCollectionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> comicId = const Value.absent(),
                Value<int> collectionId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ComicCollectionsCompanion(
                comicId: comicId,
                collectionId: collectionId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String comicId,
                required int collectionId,
                Value<int> rowid = const Value.absent(),
              }) => ComicCollectionsCompanion.insert(
                comicId: comicId,
                collectionId: collectionId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ComicCollectionsTable, ComicCollection>(table),
                  BaseReferences<
                    _$AppDb,
                    $ComicCollectionsTable,
                    ComicCollection
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ComicCollectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ComicCollectionsTable,
      ComicCollection,
      $$ComicCollectionsTableFilterComposer,
      $$ComicCollectionsTableOrderingComposer,
      $$ComicCollectionsTableAnnotationComposer,
      $$ComicCollectionsTableCreateCompanionBuilder,
      $$ComicCollectionsTableUpdateCompanionBuilder,
      (
        ComicCollection,
        BaseReferences<_$AppDb, $ComicCollectionsTable, ComicCollection>,
      ),
      ComicCollection,
      PrefetchHooks Function()
    >;
typedef $$HistoryEntriesTableCreateCompanionBuilder =
    HistoryEntriesCompanion Function({
      required String comicId,
      required String sourceId,
      required String title,
      Value<String?> cover,
      Value<String?> author,
      Value<String?> chapterId,
      Value<String?> chapterName,
      Value<int> page,
      Value<int> pageCount,
      required DateTime readAt,
      Value<int> rowid,
    });
typedef $$HistoryEntriesTableUpdateCompanionBuilder =
    HistoryEntriesCompanion Function({
      Value<String> comicId,
      Value<String> sourceId,
      Value<String> title,
      Value<String?> cover,
      Value<String?> author,
      Value<String?> chapterId,
      Value<String?> chapterName,
      Value<int> page,
      Value<int> pageCount,
      Value<DateTime> readAt,
      Value<int> rowid,
    });

class $$HistoryEntriesTableFilterComposer
    extends Composer<_$AppDb, $HistoryEntriesTable> {
  $$HistoryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$HistoryEntriesTableOrderingComposer
    extends Composer<_$AppDb, $HistoryEntriesTable> {
  $$HistoryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HistoryEntriesTableAnnotationComposer
    extends Composer<_$AppDb, $HistoryEntriesTable> {
  $$HistoryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get page =>
      $composableBuilder(column: $table.page, builder: (column) => column);

  GeneratedColumn<int> get pageCount =>
      $composableBuilder(column: $table.pageCount, builder: (column) => column);

  GeneratedColumn<DateTime> get readAt =>
      $composableBuilder(column: $table.readAt, builder: (column) => column);
}

class $$HistoryEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $HistoryEntriesTable,
          HistoryEntry,
          $$HistoryEntriesTableFilterComposer,
          $$HistoryEntriesTableOrderingComposer,
          $$HistoryEntriesTableAnnotationComposer,
          $$HistoryEntriesTableCreateCompanionBuilder,
          $$HistoryEntriesTableUpdateCompanionBuilder,
          (
            HistoryEntry,
            BaseReferences<_$AppDb, $HistoryEntriesTable, HistoryEntry>,
          ),
          HistoryEntry,
          PrefetchHooks Function()
        > {
  $$HistoryEntriesTableTableManager(_$AppDb db, $HistoryEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HistoryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HistoryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HistoryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> comicId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> chapterId = const Value.absent(),
                Value<String?> chapterName = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<int> pageCount = const Value.absent(),
                Value<DateTime> readAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HistoryEntriesCompanion(
                comicId: comicId,
                sourceId: sourceId,
                title: title,
                cover: cover,
                author: author,
                chapterId: chapterId,
                chapterName: chapterName,
                page: page,
                pageCount: pageCount,
                readAt: readAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String comicId,
                required String sourceId,
                required String title,
                Value<String?> cover = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> chapterId = const Value.absent(),
                Value<String?> chapterName = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<int> pageCount = const Value.absent(),
                required DateTime readAt,
                Value<int> rowid = const Value.absent(),
              }) => HistoryEntriesCompanion.insert(
                comicId: comicId,
                sourceId: sourceId,
                title: title,
                cover: cover,
                author: author,
                chapterId: chapterId,
                chapterName: chapterName,
                page: page,
                pageCount: pageCount,
                readAt: readAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HistoryEntriesTable, HistoryEntry>(table),
                  BaseReferences<_$AppDb, $HistoryEntriesTable, HistoryEntry>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HistoryEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $HistoryEntriesTable,
      HistoryEntry,
      $$HistoryEntriesTableFilterComposer,
      $$HistoryEntriesTableOrderingComposer,
      $$HistoryEntriesTableAnnotationComposer,
      $$HistoryEntriesTableCreateCompanionBuilder,
      $$HistoryEntriesTableUpdateCompanionBuilder,
      (
        HistoryEntry,
        BaseReferences<_$AppDb, $HistoryEntriesTable, HistoryEntry>,
      ),
      HistoryEntry,
      PrefetchHooks Function()
    >;
typedef $$DownloadTasksTableCreateCompanionBuilder =
    DownloadTasksCompanion Function({
      required String id,
      required String sourceId,
      required String comicId,
      required int sequence,
      required String chapterId,
      required String chapterName,
      required String comicTitle,
      Value<String?> cover,
      Value<String> state,
      Value<int> totalPages,
      Value<int> downloadedPages,
      Value<int> downloadedBytes,
      Value<int> attempts,
      Value<String?> error,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$DownloadTasksTableUpdateCompanionBuilder =
    DownloadTasksCompanion Function({
      Value<String> id,
      Value<String> sourceId,
      Value<String> comicId,
      Value<int> sequence,
      Value<String> chapterId,
      Value<String> chapterName,
      Value<String> comicTitle,
      Value<String?> cover,
      Value<String> state,
      Value<int> totalPages,
      Value<int> downloadedPages,
      Value<int> downloadedBytes,
      Value<int> attempts,
      Value<String?> error,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$DownloadTasksTableFilterComposer
    extends Composer<_$AppDb, $DownloadTasksTable> {
  $$DownloadTasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get downloadedPages => $composableBuilder(
    column: $table.downloadedPages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DownloadTasksTableOrderingComposer
    extends Composer<_$AppDb, $DownloadTasksTable> {
  $$DownloadTasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadedPages => $composableBuilder(
    column: $table.downloadedPages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DownloadTasksTableAnnotationComposer
    extends Composer<_$AppDb, $DownloadTasksTable> {
  $$DownloadTasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  GeneratedColumn<String> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => column,
  );

  GeneratedColumn<int> get downloadedPages => $composableBuilder(
    column: $table.downloadedPages,
    builder: (column) => column,
  );

  GeneratedColumn<int> get downloadedBytes => $composableBuilder(
    column: $table.downloadedBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<String> get error =>
      $composableBuilder(column: $table.error, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$DownloadTasksTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $DownloadTasksTable,
          DownloadTask,
          $$DownloadTasksTableFilterComposer,
          $$DownloadTasksTableOrderingComposer,
          $$DownloadTasksTableAnnotationComposer,
          $$DownloadTasksTableCreateCompanionBuilder,
          $$DownloadTasksTableUpdateCompanionBuilder,
          (
            DownloadTask,
            BaseReferences<_$AppDb, $DownloadTasksTable, DownloadTask>,
          ),
          DownloadTask,
          PrefetchHooks Function()
        > {
  $$DownloadTasksTableTableManager(_$AppDb db, $DownloadTasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DownloadTasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DownloadTasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DownloadTasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> comicId = const Value.absent(),
                Value<int> sequence = const Value.absent(),
                Value<String> chapterId = const Value.absent(),
                Value<String> chapterName = const Value.absent(),
                Value<String> comicTitle = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<int> downloadedPages = const Value.absent(),
                Value<int> downloadedBytes = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> error = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DownloadTasksCompanion(
                id: id,
                sourceId: sourceId,
                comicId: comicId,
                sequence: sequence,
                chapterId: chapterId,
                chapterName: chapterName,
                comicTitle: comicTitle,
                cover: cover,
                state: state,
                totalPages: totalPages,
                downloadedPages: downloadedPages,
                downloadedBytes: downloadedBytes,
                attempts: attempts,
                error: error,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String sourceId,
                required String comicId,
                required int sequence,
                required String chapterId,
                required String chapterName,
                required String comicTitle,
                Value<String?> cover = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<int> downloadedPages = const Value.absent(),
                Value<int> downloadedBytes = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> error = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => DownloadTasksCompanion.insert(
                id: id,
                sourceId: sourceId,
                comicId: comicId,
                sequence: sequence,
                chapterId: chapterId,
                chapterName: chapterName,
                comicTitle: comicTitle,
                cover: cover,
                state: state,
                totalPages: totalPages,
                downloadedPages: downloadedPages,
                downloadedBytes: downloadedBytes,
                attempts: attempts,
                error: error,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DownloadTasksTable, DownloadTask>(table),
                  BaseReferences<_$AppDb, $DownloadTasksTable, DownloadTask>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DownloadTasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $DownloadTasksTable,
      DownloadTask,
      $$DownloadTasksTableFilterComposer,
      $$DownloadTasksTableOrderingComposer,
      $$DownloadTasksTableAnnotationComposer,
      $$DownloadTasksTableCreateCompanionBuilder,
      $$DownloadTasksTableUpdateCompanionBuilder,
      (
        DownloadTask,
        BaseReferences<_$AppDb, $DownloadTasksTable, DownloadTask>,
      ),
      DownloadTask,
      PrefetchHooks Function()
    >;
typedef $$TrackItemsTableCreateCompanionBuilder =
    TrackItemsCompanion Function({
      Value<int> id,
      Value<String?> comicId,
      required String trackerId,
      required String remoteId,
      required String remoteTitle,
      Value<String?> remoteCover,
      Value<String?> remoteUrl,
      Value<int> status,
      Value<double> progress,
      Value<int?> remoteTotal,
      Value<int?> score,
      Value<bool> autoSync,
      Value<DateTime?> lastSyncedAt,
      required DateTime createdAt,
    });
typedef $$TrackItemsTableUpdateCompanionBuilder =
    TrackItemsCompanion Function({
      Value<int> id,
      Value<String?> comicId,
      Value<String> trackerId,
      Value<String> remoteId,
      Value<String> remoteTitle,
      Value<String?> remoteCover,
      Value<String?> remoteUrl,
      Value<int> status,
      Value<double> progress,
      Value<int?> remoteTotal,
      Value<int?> score,
      Value<bool> autoSync,
      Value<DateTime?> lastSyncedAt,
      Value<DateTime> createdAt,
    });

class $$TrackItemsTableFilterComposer
    extends Composer<_$AppDb, $TrackItemsTable> {
  $$TrackItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get trackerId => $composableBuilder(
    column: $table.trackerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteId => $composableBuilder(
    column: $table.remoteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteTitle => $composableBuilder(
    column: $table.remoteTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteCover => $composableBuilder(
    column: $table.remoteCover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remoteUrl => $composableBuilder(
    column: $table.remoteUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progress => $composableBuilder(
    column: $table.progress,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remoteTotal => $composableBuilder(
    column: $table.remoteTotal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoSync => $composableBuilder(
    column: $table.autoSync,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TrackItemsTableOrderingComposer
    extends Composer<_$AppDb, $TrackItemsTable> {
  $$TrackItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get trackerId => $composableBuilder(
    column: $table.trackerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteId => $composableBuilder(
    column: $table.remoteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteTitle => $composableBuilder(
    column: $table.remoteTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteCover => $composableBuilder(
    column: $table.remoteCover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remoteUrl => $composableBuilder(
    column: $table.remoteUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progress => $composableBuilder(
    column: $table.progress,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remoteTotal => $composableBuilder(
    column: $table.remoteTotal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoSync => $composableBuilder(
    column: $table.autoSync,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TrackItemsTableAnnotationComposer
    extends Composer<_$AppDb, $TrackItemsTable> {
  $$TrackItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get trackerId =>
      $composableBuilder(column: $table.trackerId, builder: (column) => column);

  GeneratedColumn<String> get remoteId =>
      $composableBuilder(column: $table.remoteId, builder: (column) => column);

  GeneratedColumn<String> get remoteTitle => $composableBuilder(
    column: $table.remoteTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get remoteCover => $composableBuilder(
    column: $table.remoteCover,
    builder: (column) => column,
  );

  GeneratedColumn<String> get remoteUrl =>
      $composableBuilder(column: $table.remoteUrl, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<double> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => column);

  GeneratedColumn<int> get remoteTotal => $composableBuilder(
    column: $table.remoteTotal,
    builder: (column) => column,
  );

  GeneratedColumn<int> get score =>
      $composableBuilder(column: $table.score, builder: (column) => column);

  GeneratedColumn<bool> get autoSync =>
      $composableBuilder(column: $table.autoSync, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$TrackItemsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $TrackItemsTable,
          TrackItem,
          $$TrackItemsTableFilterComposer,
          $$TrackItemsTableOrderingComposer,
          $$TrackItemsTableAnnotationComposer,
          $$TrackItemsTableCreateCompanionBuilder,
          $$TrackItemsTableUpdateCompanionBuilder,
          (TrackItem, BaseReferences<_$AppDb, $TrackItemsTable, TrackItem>),
          TrackItem,
          PrefetchHooks Function()
        > {
  $$TrackItemsTableTableManager(_$AppDb db, $TrackItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TrackItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TrackItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TrackItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> comicId = const Value.absent(),
                Value<String> trackerId = const Value.absent(),
                Value<String> remoteId = const Value.absent(),
                Value<String> remoteTitle = const Value.absent(),
                Value<String?> remoteCover = const Value.absent(),
                Value<String?> remoteUrl = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<double> progress = const Value.absent(),
                Value<int?> remoteTotal = const Value.absent(),
                Value<int?> score = const Value.absent(),
                Value<bool> autoSync = const Value.absent(),
                Value<DateTime?> lastSyncedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => TrackItemsCompanion(
                id: id,
                comicId: comicId,
                trackerId: trackerId,
                remoteId: remoteId,
                remoteTitle: remoteTitle,
                remoteCover: remoteCover,
                remoteUrl: remoteUrl,
                status: status,
                progress: progress,
                remoteTotal: remoteTotal,
                score: score,
                autoSync: autoSync,
                lastSyncedAt: lastSyncedAt,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> comicId = const Value.absent(),
                required String trackerId,
                required String remoteId,
                required String remoteTitle,
                Value<String?> remoteCover = const Value.absent(),
                Value<String?> remoteUrl = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<double> progress = const Value.absent(),
                Value<int?> remoteTotal = const Value.absent(),
                Value<int?> score = const Value.absent(),
                Value<bool> autoSync = const Value.absent(),
                Value<DateTime?> lastSyncedAt = const Value.absent(),
                required DateTime createdAt,
              }) => TrackItemsCompanion.insert(
                id: id,
                comicId: comicId,
                trackerId: trackerId,
                remoteId: remoteId,
                remoteTitle: remoteTitle,
                remoteCover: remoteCover,
                remoteUrl: remoteUrl,
                status: status,
                progress: progress,
                remoteTotal: remoteTotal,
                score: score,
                autoSync: autoSync,
                lastSyncedAt: lastSyncedAt,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TrackItemsTable, TrackItem>(table),
                  BaseReferences<_$AppDb, $TrackItemsTable, TrackItem>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TrackItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $TrackItemsTable,
      TrackItem,
      $$TrackItemsTableFilterComposer,
      $$TrackItemsTableOrderingComposer,
      $$TrackItemsTableAnnotationComposer,
      $$TrackItemsTableCreateCompanionBuilder,
      $$TrackItemsTableUpdateCompanionBuilder,
      (TrackItem, BaseReferences<_$AppDb, $TrackItemsTable, TrackItem>),
      TrackItem,
      PrefetchHooks Function()
    >;
typedef $$InstalledSourcesTableCreateCompanionBuilder =
    InstalledSourcesCompanion Function({
      required String id,
      required String name,
      required String version,
      Value<bool> enabled,
      Value<bool> isBuiltin,
      Value<int> sortOrder,
      required String entryPath,
      required String manifest,
      required DateTime installedAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$InstalledSourcesTableUpdateCompanionBuilder =
    InstalledSourcesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> version,
      Value<bool> enabled,
      Value<bool> isBuiltin,
      Value<int> sortOrder,
      Value<String> entryPath,
      Value<String> manifest,
      Value<DateTime> installedAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$InstalledSourcesTableFilterComposer
    extends Composer<_$AppDb, $InstalledSourcesTable> {
  $$InstalledSourcesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isBuiltin => $composableBuilder(
    column: $table.isBuiltin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entryPath => $composableBuilder(
    column: $table.entryPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get manifest => $composableBuilder(
    column: $table.manifest,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$InstalledSourcesTableOrderingComposer
    extends Composer<_$AppDb, $InstalledSourcesTable> {
  $$InstalledSourcesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isBuiltin => $composableBuilder(
    column: $table.isBuiltin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entryPath => $composableBuilder(
    column: $table.entryPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get manifest => $composableBuilder(
    column: $table.manifest,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$InstalledSourcesTableAnnotationComposer
    extends Composer<_$AppDb, $InstalledSourcesTable> {
  $$InstalledSourcesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<bool> get isBuiltin =>
      $composableBuilder(column: $table.isBuiltin, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get entryPath =>
      $composableBuilder(column: $table.entryPath, builder: (column) => column);

  GeneratedColumn<String> get manifest =>
      $composableBuilder(column: $table.manifest, builder: (column) => column);

  GeneratedColumn<DateTime> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$InstalledSourcesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $InstalledSourcesTable,
          InstalledSource,
          $$InstalledSourcesTableFilterComposer,
          $$InstalledSourcesTableOrderingComposer,
          $$InstalledSourcesTableAnnotationComposer,
          $$InstalledSourcesTableCreateCompanionBuilder,
          $$InstalledSourcesTableUpdateCompanionBuilder,
          (
            InstalledSource,
            BaseReferences<_$AppDb, $InstalledSourcesTable, InstalledSource>,
          ),
          InstalledSource,
          PrefetchHooks Function()
        > {
  $$InstalledSourcesTableTableManager(_$AppDb db, $InstalledSourcesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$InstalledSourcesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$InstalledSourcesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$InstalledSourcesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> version = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<bool> isBuiltin = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> entryPath = const Value.absent(),
                Value<String> manifest = const Value.absent(),
                Value<DateTime> installedAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => InstalledSourcesCompanion(
                id: id,
                name: name,
                version: version,
                enabled: enabled,
                isBuiltin: isBuiltin,
                sortOrder: sortOrder,
                entryPath: entryPath,
                manifest: manifest,
                installedAt: installedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String version,
                Value<bool> enabled = const Value.absent(),
                Value<bool> isBuiltin = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required String entryPath,
                required String manifest,
                required DateTime installedAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => InstalledSourcesCompanion.insert(
                id: id,
                name: name,
                version: version,
                enabled: enabled,
                isBuiltin: isBuiltin,
                sortOrder: sortOrder,
                entryPath: entryPath,
                manifest: manifest,
                installedAt: installedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$InstalledSourcesTable, InstalledSource>(table),
                  BaseReferences<
                    _$AppDb,
                    $InstalledSourcesTable,
                    InstalledSource
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$InstalledSourcesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $InstalledSourcesTable,
      InstalledSource,
      $$InstalledSourcesTableFilterComposer,
      $$InstalledSourcesTableOrderingComposer,
      $$InstalledSourcesTableAnnotationComposer,
      $$InstalledSourcesTableCreateCompanionBuilder,
      $$InstalledSourcesTableUpdateCompanionBuilder,
      (
        InstalledSource,
        BaseReferences<_$AppDb, $InstalledSourcesTable, InstalledSource>,
      ),
      InstalledSource,
      PrefetchHooks Function()
    >;
typedef $$SourceKvTableCreateCompanionBuilder =
    SourceKvCompanion Function({
      required String sourceId,
      required String key,
      required String value,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$SourceKvTableUpdateCompanionBuilder =
    SourceKvCompanion Function({
      Value<String> sourceId,
      Value<String> key,
      Value<String> value,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$SourceKvTableFilterComposer extends Composer<_$AppDb, $SourceKvTable> {
  $$SourceKvTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SourceKvTableOrderingComposer
    extends Composer<_$AppDb, $SourceKvTable> {
  $$SourceKvTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SourceKvTableAnnotationComposer
    extends Composer<_$AppDb, $SourceKvTable> {
  $$SourceKvTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SourceKvTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SourceKvTable,
          SourceKvData,
          $$SourceKvTableFilterComposer,
          $$SourceKvTableOrderingComposer,
          $$SourceKvTableAnnotationComposer,
          $$SourceKvTableCreateCompanionBuilder,
          $$SourceKvTableUpdateCompanionBuilder,
          (SourceKvData, BaseReferences<_$AppDb, $SourceKvTable, SourceKvData>),
          SourceKvData,
          PrefetchHooks Function()
        > {
  $$SourceKvTableTableManager(_$AppDb db, $SourceKvTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SourceKvTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SourceKvTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SourceKvTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> sourceId = const Value.absent(),
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SourceKvCompanion(
                sourceId: sourceId,
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String sourceId,
                required String key,
                required String value,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SourceKvCompanion.insert(
                sourceId: sourceId,
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SourceKvTable, SourceKvData>(table),
                  BaseReferences<_$AppDb, $SourceKvTable, SourceKvData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SourceKvTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SourceKvTable,
      SourceKvData,
      $$SourceKvTableFilterComposer,
      $$SourceKvTableOrderingComposer,
      $$SourceKvTableAnnotationComposer,
      $$SourceKvTableCreateCompanionBuilder,
      $$SourceKvTableUpdateCompanionBuilder,
      (SourceKvData, BaseReferences<_$AppDb, $SourceKvTable, SourceKvData>),
      SourceKvData,
      PrefetchHooks Function()
    >;
typedef $$ComicDetailsCacheTableCreateCompanionBuilder =
    ComicDetailsCacheCompanion Function({
      required String comicId,
      required String data,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ComicDetailsCacheTableUpdateCompanionBuilder =
    ComicDetailsCacheCompanion Function({
      Value<String> comicId,
      Value<String> data,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ComicDetailsCacheTableFilterComposer
    extends Composer<_$AppDb, $ComicDetailsCacheTable> {
  $$ComicDetailsCacheTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ComicDetailsCacheTableOrderingComposer
    extends Composer<_$AppDb, $ComicDetailsCacheTable> {
  $$ComicDetailsCacheTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get data => $composableBuilder(
    column: $table.data,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ComicDetailsCacheTableAnnotationComposer
    extends Composer<_$AppDb, $ComicDetailsCacheTable> {
  $$ComicDetailsCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get data =>
      $composableBuilder(column: $table.data, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ComicDetailsCacheTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ComicDetailsCacheTable,
          ComicDetailsCacheData,
          $$ComicDetailsCacheTableFilterComposer,
          $$ComicDetailsCacheTableOrderingComposer,
          $$ComicDetailsCacheTableAnnotationComposer,
          $$ComicDetailsCacheTableCreateCompanionBuilder,
          $$ComicDetailsCacheTableUpdateCompanionBuilder,
          (
            ComicDetailsCacheData,
            BaseReferences<
              _$AppDb,
              $ComicDetailsCacheTable,
              ComicDetailsCacheData
            >,
          ),
          ComicDetailsCacheData,
          PrefetchHooks Function()
        > {
  $$ComicDetailsCacheTableTableManager(
    _$AppDb db,
    $ComicDetailsCacheTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ComicDetailsCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ComicDetailsCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ComicDetailsCacheTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> comicId = const Value.absent(),
                Value<String> data = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ComicDetailsCacheCompanion(
                comicId: comicId,
                data: data,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String comicId,
                required String data,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ComicDetailsCacheCompanion.insert(
                comicId: comicId,
                data: data,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ComicDetailsCacheTable, ComicDetailsCacheData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDb,
                    $ComicDetailsCacheTable,
                    ComicDetailsCacheData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ComicDetailsCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ComicDetailsCacheTable,
      ComicDetailsCacheData,
      $$ComicDetailsCacheTableFilterComposer,
      $$ComicDetailsCacheTableOrderingComposer,
      $$ComicDetailsCacheTableAnnotationComposer,
      $$ComicDetailsCacheTableCreateCompanionBuilder,
      $$ComicDetailsCacheTableUpdateCompanionBuilder,
      (
        ComicDetailsCacheData,
        BaseReferences<_$AppDb, $ComicDetailsCacheTable, ComicDetailsCacheData>,
      ),
      ComicDetailsCacheData,
      PrefetchHooks Function()
    >;
typedef $$UpdateEntriesTableCreateCompanionBuilder =
    UpdateEntriesCompanion Function({
      required String chapterId,
      required String comicId,
      required String comicTitle,
      required String chapterName,
      Value<String?> cover,
      required DateTime fetchedAt,
      Value<bool> seen,
      Value<int> rowid,
    });
typedef $$UpdateEntriesTableUpdateCompanionBuilder =
    UpdateEntriesCompanion Function({
      Value<String> chapterId,
      Value<String> comicId,
      Value<String> comicTitle,
      Value<String> chapterName,
      Value<String?> cover,
      Value<DateTime> fetchedAt,
      Value<bool> seen,
      Value<int> rowid,
    });

class $$UpdateEntriesTableFilterComposer
    extends Composer<_$AppDb, $UpdateEntriesTable> {
  $$UpdateEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UpdateEntriesTableOrderingComposer
    extends Composer<_$AppDb, $UpdateEntriesTable> {
  $$UpdateEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicId => $composableBuilder(
    column: $table.comicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UpdateEntriesTableAnnotationComposer
    extends Composer<_$AppDb, $UpdateEntriesTable> {
  $$UpdateEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<String> get comicId =>
      $composableBuilder(column: $table.comicId, builder: (column) => column);

  GeneratedColumn<String> get comicTitle => $composableBuilder(
    column: $table.comicTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chapterName => $composableBuilder(
    column: $table.chapterName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  GeneratedColumn<bool> get seen =>
      $composableBuilder(column: $table.seen, builder: (column) => column);
}

class $$UpdateEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $UpdateEntriesTable,
          UpdateEntry,
          $$UpdateEntriesTableFilterComposer,
          $$UpdateEntriesTableOrderingComposer,
          $$UpdateEntriesTableAnnotationComposer,
          $$UpdateEntriesTableCreateCompanionBuilder,
          $$UpdateEntriesTableUpdateCompanionBuilder,
          (
            UpdateEntry,
            BaseReferences<_$AppDb, $UpdateEntriesTable, UpdateEntry>,
          ),
          UpdateEntry,
          PrefetchHooks Function()
        > {
  $$UpdateEntriesTableTableManager(_$AppDb db, $UpdateEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UpdateEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UpdateEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UpdateEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> chapterId = const Value.absent(),
                Value<String> comicId = const Value.absent(),
                Value<String> comicTitle = const Value.absent(),
                Value<String> chapterName = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<DateTime> fetchedAt = const Value.absent(),
                Value<bool> seen = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UpdateEntriesCompanion(
                chapterId: chapterId,
                comicId: comicId,
                comicTitle: comicTitle,
                chapterName: chapterName,
                cover: cover,
                fetchedAt: fetchedAt,
                seen: seen,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String chapterId,
                required String comicId,
                required String comicTitle,
                required String chapterName,
                Value<String?> cover = const Value.absent(),
                required DateTime fetchedAt,
                Value<bool> seen = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UpdateEntriesCompanion.insert(
                chapterId: chapterId,
                comicId: comicId,
                comicTitle: comicTitle,
                chapterName: chapterName,
                cover: cover,
                fetchedAt: fetchedAt,
                seen: seen,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UpdateEntriesTable, UpdateEntry>(table),
                  BaseReferences<_$AppDb, $UpdateEntriesTable, UpdateEntry>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UpdateEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $UpdateEntriesTable,
      UpdateEntry,
      $$UpdateEntriesTableFilterComposer,
      $$UpdateEntriesTableOrderingComposer,
      $$UpdateEntriesTableAnnotationComposer,
      $$UpdateEntriesTableCreateCompanionBuilder,
      $$UpdateEntriesTableUpdateCompanionBuilder,
      (UpdateEntry, BaseReferences<_$AppDb, $UpdateEntriesTable, UpdateEntry>),
      UpdateEntry,
      PrefetchHooks Function()
    >;
typedef $$SearchHistoryTableCreateCompanionBuilder =
    SearchHistoryCompanion Function({
      required String query,
      required DateTime searchedAt,
      Value<int> rowid,
    });
typedef $$SearchHistoryTableUpdateCompanionBuilder =
    SearchHistoryCompanion Function({
      Value<String> query,
      Value<DateTime> searchedAt,
      Value<int> rowid,
    });

class $$SearchHistoryTableFilterComposer
    extends Composer<_$AppDb, $SearchHistoryTable> {
  $$SearchHistoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SearchHistoryTableOrderingComposer
    extends Composer<_$AppDb, $SearchHistoryTable> {
  $$SearchHistoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SearchHistoryTableAnnotationComposer
    extends Composer<_$AppDb, $SearchHistoryTable> {
  $$SearchHistoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get query =>
      $composableBuilder(column: $table.query, builder: (column) => column);

  GeneratedColumn<DateTime> get searchedAt => $composableBuilder(
    column: $table.searchedAt,
    builder: (column) => column,
  );
}

class $$SearchHistoryTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SearchHistoryTable,
          SearchHistoryData,
          $$SearchHistoryTableFilterComposer,
          $$SearchHistoryTableOrderingComposer,
          $$SearchHistoryTableAnnotationComposer,
          $$SearchHistoryTableCreateCompanionBuilder,
          $$SearchHistoryTableUpdateCompanionBuilder,
          (
            SearchHistoryData,
            BaseReferences<_$AppDb, $SearchHistoryTable, SearchHistoryData>,
          ),
          SearchHistoryData,
          PrefetchHooks Function()
        > {
  $$SearchHistoryTableTableManager(_$AppDb db, $SearchHistoryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SearchHistoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SearchHistoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SearchHistoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> query = const Value.absent(),
                Value<DateTime> searchedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SearchHistoryCompanion(
                query: query,
                searchedAt: searchedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String query,
                required DateTime searchedAt,
                Value<int> rowid = const Value.absent(),
              }) => SearchHistoryCompanion.insert(
                query: query,
                searchedAt: searchedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SearchHistoryTable, SearchHistoryData>(table),
                  BaseReferences<
                    _$AppDb,
                    $SearchHistoryTable,
                    SearchHistoryData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SearchHistoryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SearchHistoryTable,
      SearchHistoryData,
      $$SearchHistoryTableFilterComposer,
      $$SearchHistoryTableOrderingComposer,
      $$SearchHistoryTableAnnotationComposer,
      $$SearchHistoryTableCreateCompanionBuilder,
      $$SearchHistoryTableUpdateCompanionBuilder,
      (
        SearchHistoryData,
        BaseReferences<_$AppDb, $SearchHistoryTable, SearchHistoryData>,
      ),
      SearchHistoryData,
      PrefetchHooks Function()
    >;

class $AppDbManager {
  final _$AppDb _db;
  $AppDbManager(this._db);
  $$LibraryComicsTableTableManager get libraryComics =>
      $$LibraryComicsTableTableManager(_db, _db.libraryComics);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db, _db.chapters);
  $$CollectionsTableTableManager get collections =>
      $$CollectionsTableTableManager(_db, _db.collections);
  $$ComicCollectionsTableTableManager get comicCollections =>
      $$ComicCollectionsTableTableManager(_db, _db.comicCollections);
  $$HistoryEntriesTableTableManager get historyEntries =>
      $$HistoryEntriesTableTableManager(_db, _db.historyEntries);
  $$DownloadTasksTableTableManager get downloadTasks =>
      $$DownloadTasksTableTableManager(_db, _db.downloadTasks);
  $$TrackItemsTableTableManager get trackItems =>
      $$TrackItemsTableTableManager(_db, _db.trackItems);
  $$InstalledSourcesTableTableManager get installedSources =>
      $$InstalledSourcesTableTableManager(_db, _db.installedSources);
  $$SourceKvTableTableManager get sourceKv =>
      $$SourceKvTableTableManager(_db, _db.sourceKv);
  $$ComicDetailsCacheTableTableManager get comicDetailsCache =>
      $$ComicDetailsCacheTableTableManager(_db, _db.comicDetailsCache);
  $$UpdateEntriesTableTableManager get updateEntries =>
      $$UpdateEntriesTableTableManager(_db, _db.updateEntries);
  $$SearchHistoryTableTableManager get searchHistory =>
      $$SearchHistoryTableTableManager(_db, _db.searchHistory);
}
