import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/database/daos/source_kv_dao.dart';
import '../../../core/network/client.dart';
import 'media_server.dart';
import 'mikan.dart';
import 'play_common.dart';
import 'web_source.dart';

/// 番剧播放源的设置都存在键值表的这个命名空间下，会随备份一起导出。
const String animeSourcesNamespace = '_anime';
const String _configKey = 'config';
const String _subscriptionPrefix = 'sub:';

/// 随应用附带的订阅：网页源 + 动漫花园 RSS。首次启动或版本升级时自动装上。
const String builtinSubscriptionUrl = 'builtin:recommended';
///
/// 2：去掉已经失效的稀饭动漫（旧域名停用，新站改成前端渲染）和 girigiri（搜索页改成前端渲染，并拦截第三方数据源），
/// 改正嘀嗒影视的搜索地址。装过第 1 版的会换成这一版。
const int builtinSourcesVersion = 2;

/// 一个订阅：地址（粘贴的配置用 `paste:` 开头的假地址）、更新时间和解析出的网页源。
class AnimeSubscription {
  const AnimeSubscription({required this.url, required this.updatedAt, required this.content});

  final String url;
  final DateTime updatedAt;
  final SubscriptionContent content;

  bool get pasted => url.startsWith('paste:');

  /// 随应用附带的订阅，没有订阅地址可以「更新」。
  bool get builtin => url.startsWith('builtin:');

  String get title {
    if (content.name.isNotEmpty) return content.name;
    if (pasted) return '粘贴的配置';
    return Uri.tryParse(url)?.host ?? url;
  }

  /// 订阅里每个源的唯一键，用来记住启用状态。
  String keyOf(WebSource source) => '$url#${source.id}';

  /// RSS 源和网页源分开记启用状态，避免同名 id 撞在一起。
  String keyOfRss(RssSource source) => '$url#rss:${source.id}';
}

/// 番剧播放源的全部设置。
class AnimeSourceSettings {
  const AnimeSourceSettings({
    this.subscriptions = const <AnimeSubscription>[],
    this.disabled = const <String>{},
    this.servers = const <MediaServer>[],
    this.mikan = true,
    this.mikanHost = 'mikanime.tv',
    this.animeGarden = true,
  });

  final List<AnimeSubscription> subscriptions;

  /// 被用户关掉的网页源（[AnimeSubscription.keyOf]）。新加的源默认启用。
  final Set<String> disabled;
  final List<MediaServer> servers;
  final bool mikan;
  final String mikanHost;

  /// 动漫花园镜像（AnimeGarden）：蜜柑连不上时用它的 BT 资源。
  final bool animeGarden;

  /// 启用中的网页源，按订阅顺序排列。
  List<(AnimeSubscription, WebSource)> get enabledWebSources => <(AnimeSubscription, WebSource)>[
    for (final subscription in subscriptions)
      for (final source in subscription.content.sources)
        if (!disabled.contains(subscription.keyOf(source))) (subscription, source),
  ];

  /// 启用中的 RSS 源（nyaa、动漫花园等），按订阅顺序排列。
  List<(AnimeSubscription, RssSource)> get enabledRssSources => <(AnimeSubscription, RssSource)>[
    for (final subscription in subscriptions)
      for (final source in subscription.content.rssSources)
        if (!disabled.contains(subscription.keyOfRss(source))) (subscription, source),
  ];

  bool get isEmpty =>
      enabledWebSources.isEmpty && enabledRssSources.isEmpty && servers.isEmpty && !mikan && !animeGarden;
}

final FutureProvider<AnimeSourceSettings> animeSourcesProvider = FutureProvider<AnimeSourceSettings>((ref) async {
  final store = AnimeSourceStore(ref.watch(sourceKvDaoProvider));
  // 内置订阅只在首次启动或版本升级时写一次；用户删掉后不会再被强塞回来。
  // 装不上（资源损坏等）时只记日志，不能让用户自己加的源也跟着用不了。
  try {
    await store.ensureBuiltins();
  } catch (error, stack) {
    ref.read(loggerProvider).e('anime', '安装内置番剧源失败', error, stack);
  }
  return store.load();
});

/// 读写番剧播放源设置。写完后调用方 `ref.invalidate(animeSourcesProvider)` 刷新。
class AnimeSourceStore {
  const AnimeSourceStore(this.kv);

  final SourceKvDao kv;

  Future<Map<String, Object?>> _config() async {
    final raw = await kv.read(animeSourcesNamespace, _configKey);
    if (raw == null) return <String, Object?>{};
    try {
      final data = jsonDecode(raw);
      return data is Map<String, Object?> ? data : <String, Object?>{};
    } on FormatException {
      return <String, Object?>{};
    }
  }

  Future<void> _save(Map<String, Object?> config) =>
      kv.write(animeSourcesNamespace, _configKey, jsonEncode(config));

  Future<AnimeSourceSettings> load() async {
    final config = await _config();
    final texts = await kv.readWithPrefix(animeSourcesNamespace, _subscriptionPrefix);
    final subscriptions = <AnimeSubscription>[];
    for (final entry in _list(config['subscriptions'])) {
      if (entry is! Map) continue;
      final url = '${entry['url'] ?? ''}';
      final text = texts[url];
      if (url.isEmpty || text == null) continue;
      SubscriptionContent content;
      try {
        content = parseSubscription(text);
      } on FormatException {
        content = const SubscriptionContent(sources: <WebSource>[]);
      }
      subscriptions.add(
        AnimeSubscription(
          url: url,
          updatedAt: DateTime.tryParse('${entry['updatedAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
          content: content,
        ),
      );
    }
    final host = config['mikanHost'];
    return AnimeSourceSettings(
      subscriptions: subscriptions,
      disabled: <String>{for (final key in _list(config['disabled'])) '$key'},
      servers: <MediaServer>[
        for (final server in _list(config['servers']))
          if (server is Map<String, Object?>) MediaServer.fromJson(server),
      ],
      mikan: config['mikan'] != false,
      mikanHost: host is String && mikanHosts.contains(host) ? host : mikanHosts.first,
      animeGarden: config['animeGarden'] != false,
    );
  }

  static List<Object?> _list(Object? value) => value is List ? value : const <Object?>[];

  /// 安装或升级随应用附带的订阅（网页源 + 动漫花园 RSS）。
  ///
  /// 只在首次启动或版本号变大时写一次，之后用户删掉或停用都按用户的选择来。
  Future<void> ensureBuiltins() async {
    final config = await _config();
    final version = config['builtinSourcesVersion'];
    if (version is int && version >= builtinSourcesVersion) return;
    final text = await rootBundle.loadString('assets/media/anime_builtin_sources.json');
    final content = parseSubscription(text);
    if (content.sources.isEmpty && content.rssSources.isEmpty) return;
    final list = <Object?>[
      for (final entry in _list(config['subscriptions']))
        if (entry is Map && entry['url'] != builtinSubscriptionUrl) entry,
    ];
    list.insert(0, <String, Object?>{
      'url': builtinSubscriptionUrl,
      'updatedAt': DateTime.now().toIso8601String(),
    });
    await kv.attachedDatabase.transaction(() async {
      await kv.write(animeSourcesNamespace, '$_subscriptionPrefix$builtinSubscriptionUrl', text);
      await _save(<String, Object?>{
        ...config,
        'subscriptions': list,
        'builtinSourcesVersion': builtinSourcesVersion,
      });
    });
  }

  /// 保存订阅内容。地址已存在时覆盖（即更新）。返回解析出的内容，格式不对时抛 [FormatException]。
  Future<SubscriptionContent> putSubscription(String url, String text) async {
    final content = parseSubscription(text);
    if (content.sources.isEmpty && content.rssSources.isEmpty) {
      throw FormatException(
        content.skipped > 0 ? '订阅里的 ${content.skipped} 个源都不是网页源（web-selector）或 RSS，暂不支持' : '订阅里没有数据源',
      );
    }
    final config = await _config();
    final list = <Object?>[
      for (final entry in _list(config['subscriptions']))
        if (entry is Map && entry['url'] != url) entry,
    ];
    final old = _list(config['subscriptions']).indexWhere((e) => e is Map && e['url'] == url);
    final record = <String, Object?>{'url': url, 'updatedAt': DateTime.now().toIso8601String()};
    list.insert(old < 0 ? list.length : old, record);
    await kv.attachedDatabase.transaction(() async {
      await kv.write(animeSourcesNamespace, '$_subscriptionPrefix$url', text);
      await _save(<String, Object?>{...config, 'subscriptions': list});
    });
    return content;
  }

  Future<void> removeSubscription(String url) async {
    final config = await _config();
    await kv.attachedDatabase.transaction(() async {
      await kv.remove(animeSourcesNamespace, '$_subscriptionPrefix$url');
      await _save(<String, Object?>{
        ...config,
        'subscriptions': <Object?>[
          for (final entry in _list(config['subscriptions']))
            if (entry is Map && entry['url'] != url) entry,
        ],
        'disabled': <Object?>[
          for (final key in _list(config['disabled']))
            if (!'$key'.startsWith('$url#')) key,
        ],
      });
    });
  }

  Future<void> setEnabled(String key, bool enabled) async {
    final config = await _config();
    final disabled = <String>{for (final k in _list(config['disabled'])) '$k'};
    enabled ? disabled.remove(key) : disabled.add(key);
    await _save(<String, Object?>{...config, 'disabled': disabled.toList()});
  }

  Future<void> putServer(MediaServer server) async {
    final config = await _config();
    final servers = <Object?>[
      for (final entry in _list(config['servers']))
        if (entry is Map<String, Object?> && MediaServer.fromJson(entry).id != server.id) entry,
      server.toJson(),
    ];
    await _save(<String, Object?>{...config, 'servers': servers});
  }

  Future<void> removeServer(String id) async {
    final config = await _config();
    await _save(<String, Object?>{
      ...config,
      'servers': <Object?>[
        for (final entry in _list(config['servers']))
          if (entry is Map<String, Object?> && MediaServer.fromJson(entry).id != id) entry,
      ],
    });
  }

  Future<void> setMikan({bool? enabled, String? host}) async {
    final config = await _config();
    await _save(<String, Object?>{
      ...config,
      'mikan': ?enabled,
      if (host != null && mikanHosts.contains(host)) 'mikanHost': host,
    });
  }

  Future<void> setAnimeGarden({required bool enabled}) async {
    final config = await _config();
    await _save(<String, Object?>{...config, 'animeGarden': enabled});
  }
}

/// 用应用的网络客户端（代理、超时、请求日志都跟随设置）取文字。
class AppTextFetcher implements TextFetcher {
  const AppTextFetcher(this.http, this.sourceId, {this.requestsPerSecond});

  final AppHttpClient http;
  final String sourceId;
  final double? requestsPerSecond;

  Future<String> _send(Uri url, Options options, {Object? body}) async {
    final dio = await http.clientFor(sourceId, requestsPerSecond: requestsPerSecond);
    try {
      final response = await dio.requestUri<String>(
        url,
        data: body,
        options: options.copyWith(responseType: ResponseType.plain),
      );
      return response.data ?? '';
    } on DioException catch (error) {
      throw mapDioError(error, url: url.toString());
    }
  }

  @override
  Future<String> get(Uri url, {Map<String, String> headers = const <String, String>{}}) =>
      _send(url, Options(method: 'GET', headers: headers));

  @override
  Future<String> post(Uri url, Object body, {Map<String, String> headers = const <String, String>{}}) =>
      _send(url, Options(method: 'POST', headers: headers, contentType: Headers.jsonContentType), body: body);
}

/// 每个站点一个限速器：网页源按配置的请求间隔，最快每秒 2 次、最慢 2 秒一次。
TextFetcher animeFetcher(AppHttpClient http, String site, {int intervalMs = 500}) {
  final perSecond = (1000 / intervalMs.clamp(500, 2000)).toDouble();
  return AppTextFetcher(http, '_anime.$site', requestsPerSecond: perSecond);
}
