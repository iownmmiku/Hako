import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/core/network/proxy.dart';

class _FakeReader implements SystemProxyReader {
  _FakeReader(this.value);

  SystemProxy? value;
  int calls = 0;

  @override
  Future<SystemProxy?> read() async {
    calls++;
    return value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProxyResolver', () {
    test('直连模式永远返回 null', () async {
      final resolver = ProxyResolver(reader: _FakeReader(null));
      expect(await resolver.resolve(config: ProxyConfig.direct), isNull);
    });

    test('手动模式返回 PROXY 指令', () async {
      final resolver = ProxyResolver(reader: _FakeReader(null));
      expect(
        await resolver.resolve(
          config: const ProxyConfig(
            mode: ProxyMode.manual,
            host: '127.0.0.1',
            port: 7890,
          ),
        ),
        'PROXY 127.0.0.1:7890',
      );
    });

    test('手动模式但没填地址时按直连处理', () async {
      final resolver = ProxyResolver(reader: _FakeReader(null));
      expect(
        await resolver.resolve(
          config: const ProxyConfig(mode: ProxyMode.manual),
        ),
        isNull,
      );
    });

    test('跟随系统时读取并缓存系统代理', () async {
      final reader = _FakeReader(
        const SystemProxy(host: '192.168.1.1', port: 8080),
      );
      final resolver = ProxyResolver(reader: reader);
      const config = ProxyConfig(mode: ProxyMode.system);

      expect(await resolver.resolve(config: config), 'PROXY 192.168.1.1:8080');
      expect(await resolver.resolve(config: config), 'PROXY 192.168.1.1:8080');
      expect(reader.calls, 1, reason: '第二次应该用缓存');

      resolver.invalidate();
      await resolver.resolve(config: config);
      expect(reader.calls, 2, reason: 'invalidate 之后应该重新读取');
    });

    test('系统没有配置代理时直连', () async {
      final resolver = ProxyResolver(reader: _FakeReader(null));
      expect(
        await resolver.resolve(
          config: const ProxyConfig(mode: ProxyMode.system),
        ),
        isNull,
      );
    });

    test('默认用 resolve 的 config 参数，不传时用 defaultConfig', () async {
      final reader = _FakeReader(const SystemProxy(host: 'h', port: 1));
      final resolver = ProxyResolver(
        reader: reader,
        defaultConfig: const ProxyConfig(mode: ProxyMode.system),
      );
      expect(await resolver.resolve(), 'PROXY h:1');
    });
  });

  group('MethodChannelSystemProxyReader', () {
    const channel = MethodChannel('mangaflow/system');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('从原生层读出 host 和 port', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'getProxy');
            return <String, Object?>{'host': '10.0.0.2', 'port': 8080};
          });
      final proxy = await const MethodChannelSystemProxyReader().read();
      expect(proxy?.host, '10.0.0.2');
      expect(proxy?.port, 8080);
    });

    test('原生层返回 null 或参数不完整时视为没有代理', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final reader = const MethodChannelSystemProxyReader();
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      expect(await reader.read(), isNull);

      messenger.setMockMethodCallHandler(
        channel,
        (call) async => <String, Object?>{'host': '', 'port': 8080},
      );
      expect(await reader.read(), isNull);

      messenger.setMockMethodCallHandler(
        channel,
        (call) async => <String, Object?>{'host': 'h', 'port': 'abc'},
      );
      expect(await reader.read(), isNull);
    });
  });
}
