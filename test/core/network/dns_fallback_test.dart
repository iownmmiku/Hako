import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/network/dns_fallback.dart';

String _answer(List<Map<String, Object?>> answers, {int status = 0}) =>
    jsonEncode(<String, Object?>{'Status': status, 'Answer': answers});

Map<String, Object?> _a(String ip, {int ttl = 600}) => <String, Object?>{'name': 'x.', 'type': 1, 'TTL': ttl, 'data': ip};

void main() {
  group('parseDohAnswer', () {
    test('只取 A 记录，跳过 CNAME 和 IPv6', () {
      final body = _answer(<Map<String, Object?>>[
        <String, Object?>{'name': 'a.', 'type': 5, 'TTL': 60, 'data': 'b.example.'},
        _a('1.2.3.4', ttl: 120),
        <String, Object?>{'name': 'b.', 'type': 1, 'TTL': 60, 'data': '::1'},
        _a('5.6.7.8'),
      ]);
      final parsed = parseDohAnswer(body);
      expect(parsed.map((answer) => answer.address.address), <String>['1.2.3.4', '5.6.7.8']);
      expect(parsed.first.ttl, 120);
    });

    test('查无此域名、格式不对时返回空列表', () {
      expect(parseDohAnswer(_answer(const <Map<String, Object?>>[], status: 3)), isEmpty);
      expect(parseDohAnswer('<html>blocked</html>'), isEmpty);
      expect(parseDohAnswer('{"Status":0}'), isEmpty);
    });
  });

  group('DnsFallback', () {
    test('系统能解析时不介入，结果记一分钟', () async {
      var lookups = 0;
      var fetches = 0;
      final dns = DnsFallback(
        systemLookup: (host) async {
          lookups++;
          return <InternetAddress>[InternetAddress('9.9.9.9')];
        },
        fetch: (url) async {
          fetches++;
          return _answer(<Map<String, Object?>>[_a('1.2.3.4')]);
        },
      );
      expect(await dns.overrideFor('ok.example'), isNull);
      expect(await dns.overrideFor('ok.example'), isNull);
      expect(lookups, 1);
      expect(fetches, 0);
    });

    test('系统解析失败时用公共 DNS，结果按 TTL 缓存（至少 5 分钟）', () async {
      var now = DateTime(2026, 12, 15, 12);
      final asked = <Uri>[];
      final dns = DnsFallback(
        systemLookup: (host) async => throw const SocketException('Failed host lookup'),
        fetch: (url) async {
          asked.add(url);
          return _answer(<Map<String, Object?>>[_a('112.121.184.134', ttl: 1)]);
        },
        clock: () => now,
      );
      final first = await dns.overrideFor('www.manwacs.cc');
      expect(first?.single.address, '112.121.184.134');
      expect(asked.single.host, '223.5.5.5');
      expect(asked.single.queryParameters, <String, String>{'name': 'www.manwacs.cc', 'type': 'A'});
      now = now.add(const Duration(minutes: 4));
      expect((await dns.overrideFor('www.manwacs.cc'))?.single.address, '112.121.184.134');
      expect(asked, hasLength(1));
      now = now.add(const Duration(minutes: 2));
      await dns.overrideFor('www.manwacs.cc');
      expect(asked, hasLength(2));
    });

    test('系统解析一直不回来时按超时切到公共 DNS', () async {
      final dns = DnsFallback(
        systemLookup: (host) => Completer<List<InternetAddress>>().future,
        fetch: (url) async => _answer(<Map<String, Object?>>[_a('1.2.3.4')]),
        systemTimeout: const Duration(milliseconds: 20),
      );
      expect((await dns.overrideFor('slow.example'))?.single.address, '1.2.3.4');
    });

    test('第一个公共 DNS 不通时换第二个；都查不到时返回 null，照常报原来的错', () async {
      final asked = <String>[];
      final dns = DnsFallback(
        systemLookup: (host) async => throw const SocketException('Failed host lookup'),
        fetch: (url) async {
          asked.add(url.host);
          if (url.host == '223.5.5.5') throw const SocketException('unreachable');
          return url.queryParameters['name'] == 'gone.example'
              ? _answer(const <Map<String, Object?>>[], status: 3)
              : _answer(<Map<String, Object?>>[_a('1.2.3.4')]);
        },
      );
      expect((await dns.overrideFor('fine.example'))?.single.address, '1.2.3.4');
      expect(asked, <String>['223.5.5.5', '223.6.6.6']);
      expect(await dns.overrideFor('gone.example'), isNull);
    });

    test('IP 和 localhost 不查', () async {
      final dns = DnsFallback(
        systemLookup: (host) async => fail('不该查 $host'),
        fetch: (url) async => fail('不该查 $url'),
      );
      expect(await dns.overrideFor('127.0.0.1'), isNull);
      expect(await dns.overrideFor('localhost'), isNull);
    });

    test('同一个域名并发查询只查一次，而且都能拿到结果（不会自己等自己）', () async {
      var fetches = 0;
      final dns = DnsFallback(
        systemLookup: (host) async => throw const SocketException('Failed host lookup'),
        fetch: (url) async {
          fetches++;
          return _answer(<Map<String, Object?>>[_a('1.2.3.4')]);
        },
      );
      final results = await Future.wait(<Future<List<InternetAddress>?>>[
        dns.overrideFor('same.example'),
        dns.overrideFor('same.example'),
      ]).timeout(const Duration(seconds: 5));
      expect(results.map((list) => list?.single.address), <String>['1.2.3.4', '1.2.3.4']);
      expect(fetches, 1);
    });
  });

  test('HttpClient 装上兜底后，系统解析不了的域名按公共 DNS 给的地址连上', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..write('host=${request.headers.host}')
        ..close();
    });
    final dns = DnsFallback(
      systemLookup: (host) async => throw const SocketException('Failed host lookup'),
      fetch: (url) async => _answer(<Map<String, Object?>>[_a('127.0.0.1')]),
    );
    // 直连：走代理时由代理解析域名，兜底不介入（测试机上可能设了 HTTP_PROXY）。
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
    installDnsFallback(client, dns);
    final request = await client.getUrl(Uri.parse('http://blocked.example:${server.port}/'));
    final response = await request.close();
    expect(response.statusCode, 200);
    // Host 头仍是原域名，站点按域名分流的虚拟主机不受影响。
    expect(await response.transform(utf8.decoder).join(), 'host=blocked.example');
  });
}
