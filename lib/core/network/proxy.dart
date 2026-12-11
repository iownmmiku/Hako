import 'package:flutter/services.dart';

/// 代理模式。
enum ProxyMode {
  /// 始终直连。
  direct,

  /// 跟随系统代理（Android 上读取 Wi-Fi 或 APN 的代理设置）。
  system,

  /// 使用用户手动填写的 HTTP 代理。
  manual;

  String get label => switch (this) {
    ProxyMode.direct => '直连',
    ProxyMode.system => '跟随系统',
    ProxyMode.manual => '手动设置',
  };
}

/// 一份代理解析结果，对应 `HttpClient.findProxy` 期望的格式。
class ProxyConfig {
  const ProxyConfig({required this.mode, this.host = '', this.port = 0});

  final ProxyMode mode;
  final String host;
  final int port;

  static const ProxyConfig direct = ProxyConfig(mode: ProxyMode.direct);

  bool get hasManualProxy =>
      mode == ProxyMode.manual && host.trim().isNotEmpty && port > 0;

  /// 手动模式下的 `host:port`。
  String get manualAuthority => '$host:$port';

  ProxyConfig copyWith({ProxyMode? mode, String? host, int? port}) =>
      ProxyConfig(
        mode: mode ?? this.mode,
        host: host ?? this.host,
        port: port ?? this.port,
      );
}

/// 读取到的系统代理。PAC 形式的代理目前不支持，只用 host/port。
class SystemProxy {
  const SystemProxy({required this.host, required this.port, this.pacUrl});

  final String host;
  final int port;
  final String? pacUrl;

  String get authority => '$host:$port';
}

/// 系统代理的读取接口，便于在测试里替换。
abstract interface class SystemProxyReader {
  Future<SystemProxy?> read();
}

/// 通过原生方法通道读取 Android 的默认代理。
class MethodChannelSystemProxyReader implements SystemProxyReader {
  const MethodChannelSystemProxyReader([
    this.channel = const MethodChannel('mangaflow/system'),
  ]);

  final MethodChannel channel;

  @override
  Future<SystemProxy?> read() async {
    try {
      final raw = await channel.invokeMethod<Map<Object?, Object?>>(
        'getProxy',
      );
      if (raw == null) return null;
      final host = raw['host']?.toString() ?? '';
      final port = raw['port'];
      if (host.isEmpty || port is! num || port.toInt() <= 0) return null;
      return SystemProxy(
        host: host,
        port: port.toInt(),
        pacUrl: raw['pacUrl']?.toString(),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// 根据设置和平台情况给出“实际生效”的代理。
class ProxyResolver {
  ProxyResolver({SystemProxyReader? reader, this.defaultConfig = ProxyConfig.direct})
    : _reader = reader ?? MethodChannelSystemProxyReader();

  final SystemProxyReader _reader;
  ProxyConfig defaultConfig;

  SystemProxy? _cachedSystemProxy;
  bool _systemProxyLoaded = false;

  /// 返回 `PROXY host:port` 形式的代理指令；为 null 表示直连。
  Future<String?> resolve({ProxyConfig? config}) async {
    final effective = config ?? defaultConfig;
    switch (effective.mode) {
      case ProxyMode.direct:
        return null;
      case ProxyMode.manual:
        return effective.hasManualProxy
            ? 'PROXY ${effective.manualAuthority}'
            : null;
      case ProxyMode.system:
        final system = await _systemProxy();
        return system == null ? null : 'PROXY ${system.authority}';
    }
  }

  Future<SystemProxy?> _systemProxy() async {
    if (!_systemProxyLoaded) {
      _cachedSystemProxy = await _reader.read();
      _systemProxyLoaded = true;
    }
    return _cachedSystemProxy;
  }

  /// 系统代理可能随网络切换而变化，回到前台时调用一次。
  void invalidate() {
    _systemProxyLoaded = false;
    _cachedSystemProxy = null;
  }
}
