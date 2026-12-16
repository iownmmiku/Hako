import 'dart:convert';
import 'dart:math';

import '../../../app/app_info.dart';
import 'play_common.dart';

enum ServerKind {
  jellyfin('Jellyfin'),
  emby('Emby');

  const ServerKind(this.label);
  final String label;
}

/// 登录过的一台自建媒体服务器。保存的是登录换来的令牌，不保存密码。
class MediaServer {
  const MediaServer({
    required this.kind,
    required this.server,
    required this.userId,
    required this.token,
    required this.deviceId,
    this.username = '',
    this.serverName = '',
  });

  factory MediaServer.fromJson(Map<String, Object?> json) => MediaServer(
    kind: ServerKind.values.asNameMap()[json['kind']] ?? ServerKind.jellyfin,
    server: '${json['server'] ?? ''}',
    userId: '${json['userId'] ?? ''}',
    token: '${json['token'] ?? ''}',
    deviceId: '${json['deviceId'] ?? ''}',
    username: '${json['username'] ?? ''}',
    serverName: '${json['serverName'] ?? ''}',
  );

  final ServerKind kind;

  /// 用户填的服务器地址，去掉了末尾的斜杠。
  final String server;
  final String userId, token, deviceId, username, serverName;

  String get id => '${kind.name}|$server|$userId';

  String get title => serverName.isNotEmpty ? serverName : Uri.tryParse(server)?.host ?? server;

  /// API 的根地址。Emby 的接口在 /emby 下面。
  String get apiBase => kind == ServerKind.emby && !server.endsWith('/emby') ? '$server/emby' : server;

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'server': server,
    'userId': userId,
    'token': token,
    'deviceId': deviceId,
    'username': username,
    'serverName': serverName,
  };

  /// 每个请求都带的身份信息。Jellyfin 新版只认 Authorization，Emby 和旧版 Jellyfin 认 X-Emby-*，两种都带上。
  Map<String, String> get headers => authHeaders(deviceId, token: token);
}

const String _client = 'Hako';

Map<String, String> authHeaders(String deviceId, {String? token}) {
  final value =
      'MediaBrowser Client="$_client", Device="Android", DeviceId="$deviceId", Version="$appVersion"'
      '${token == null ? '' : ', Token="$token"'}';
  return <String, String>{
    'Authorization': value,
    'X-Emby-Authorization': value,
    'X-Emby-Token': ?token,
  };
}

String newDeviceId() {
  final random = Random.secure();
  return List<String>.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

/// 规范用户填的地址：补上 http://，去掉末尾斜杠。不像网址时返回 null。
String? normalizeServerUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'http://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    return null;
  }
  return text.replaceFirst(RegExp(r'/+$'), '');
}

/// 服务器上的剧集或电影。
class ServerItem {
  const ServerItem({required this.id, required this.name, required this.type, this.year});

  final String id, name, type;
  final int? year;

  bool get isSeries => type == 'Series';
}

/// 一集。[season] 是季名，电影为空。
class ServerEpisode {
  const ServerEpisode({required this.id, required this.name, this.number, this.season = ''});

  final String id, name, season;
  final int? number;
}

/// 和服务器打交道的几件事：登录、搜索、列剧集、拼播放地址。
class MediaServerClient {
  const MediaServerClient(this.fetch);

  final TextFetcher fetch;

  Future<Object?> _json(Future<String> request) async {
    final body = await request;
    try {
      return jsonDecode(body);
    } on FormatException {
      throw const FormatException('服务器返回的不是 JSON，地址可能填错了');
    }
  }

  /// 用户名密码换令牌。密码只用这一次，不保存。
  Future<MediaServer> login(ServerKind kind, String server, String username, String password) async {
    final deviceId = newDeviceId();
    final draft = MediaServer(kind: kind, server: server, userId: '', token: '', deviceId: deviceId);
    final data = await _json(
      fetch.post(
        Uri.parse('${draft.apiBase}/Users/AuthenticateByName'),
        <String, String>{'Username': username, 'Pw': password},
        headers: <String, String>{...authHeaders(deviceId), 'Content-Type': 'application/json'},
      ),
    );
    if (data is! Map || data['AccessToken'] is! String || data['User'] is! Map) {
      throw const FormatException('登录失败，服务器没有返回令牌');
    }
    final user = data['User'] as Map;
    var serverName = '';
    try {
      final info = await _json(fetch.get(Uri.parse('${draft.apiBase}/System/Info/Public')));
      if (info is Map && info['ServerName'] is String) serverName = info['ServerName'] as String;
    } catch (_) {
      // 服务器名只用来显示，取不到就用主机名，不影响登录。
    }
    return MediaServer(
      kind: kind,
      server: server,
      userId: '${user['Id']}',
      token: data['AccessToken'] as String,
      deviceId: deviceId,
      username: user['Name'] is String ? user['Name'] as String : username,
      serverName: serverName,
    );
  }

  /// 按名字找剧集和电影。
  Future<List<ServerItem>> search(MediaServer server, String keyword) async {
    final query = <String, String>{
      'SearchTerm': keyword,
      'IncludeItemTypes': 'Series,Movie',
      'Recursive': 'true',
      'Limit': '30',
      'Fields': 'ProductionYear',
    };
    // 新版 Jellyfin 去掉了 /Users/{id}/Items，改成 /Items?userId=；Emby 还是旧写法。
    final uri = server.kind == ServerKind.jellyfin
        ? Uri.parse('${server.apiBase}/Items').replace(queryParameters: {...query, 'userId': server.userId})
        : Uri.parse('${server.apiBase}/Users/${server.userId}/Items').replace(queryParameters: query);
    final data = await _json(fetch.get(uri, headers: server.headers));
    final items = data is Map ? data['Items'] : null;
    if (items is! List) return const <ServerItem>[];
    return <ServerItem>[
      for (final item in items)
        if (item is Map && item['Id'] != null && item['Name'] is String)
          ServerItem(
            id: '${item['Id']}',
            name: item['Name'] as String,
            type: '${item['Type'] ?? ''}',
            year: item['ProductionYear'] is int ? item['ProductionYear'] as int : null,
          ),
    ];
  }

  /// 剧集的所有集，电影就是它自己。
  Future<List<ServerEpisode>> episodes(MediaServer server, ServerItem item) async {
    if (!item.isSeries) return <ServerEpisode>[ServerEpisode(id: item.id, name: item.name, number: 1)];
    final uri = Uri.parse('${server.apiBase}/Shows/${item.id}/Episodes').replace(
      queryParameters: <String, String>{'UserId': server.userId, 'userId': server.userId},
    );
    final data = await _json(fetch.get(uri, headers: server.headers));
    final items = data is Map ? data['Items'] : null;
    if (items is! List) return const <ServerEpisode>[];
    return <ServerEpisode>[
      for (final episode in items)
        if (episode is Map && episode['Id'] != null)
          ServerEpisode(
            id: '${episode['Id']}',
            name: episode['Name'] is String ? episode['Name'] as String : '',
            number: episode['IndexNumber'] is int ? episode['IndexNumber'] as int : null,
            season: episode['SeasonName'] is String
                ? episode['SeasonName'] as String
                : episode['ParentIndexNumber'] is int
                ? '第 ${episode['ParentIndexNumber']} 季'
                : '',
          ),
    ];
  }

  /// 原文件直出的播放地址。令牌放在请求头里，不写进地址。
  String streamUrl(MediaServer server, String itemId) =>
      '${server.apiBase}/Videos/$itemId/stream?static=true&mediaSourceId=$itemId';
}
