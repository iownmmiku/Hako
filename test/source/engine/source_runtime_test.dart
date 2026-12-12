import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/source/engine/flutter_js_engine.dart';
import 'package:mangaflow/source/engine/source_runtime.dart';

import '../../support/native_engine.dart';

// 用真引擎 + 真实的预置脚本，验证从 Dart 调进源脚本、再经桥回到 Dart 的整条链路。

const _source = r'''
class Sample extends Source {
  explore = [{
    title: '最近更新',
    load: async (page) => ({ comics: [new Comic({ id: 'a', title: 'A', cover: undefined })], maxPage: 3 }),
  }]
  search = {
    optionList: [{ type: 'select', label: '排序', options: ['hot-热门', 'new-最新'], default: 'hot' }],
    load: async (keyword, options, page) => ({ comics: [] }),
  }
  comic = {
    loadInfo: async (id) => new ComicDetails({ title: 'T', chapters: [new Chapter({ id: 'c1', title: '第1话' })] }),
    loadPages: async (comicId, chapterId) => [new Page({ index: 0, url: 'https://img/0.jpg', headers: { referer: 'https://site/' } })],
  }
  settings = { lang: { title: '语言', type: 'select', options: [{ value: 'zh', text: '中文' }], default: 'zh' } }

  async fetchTitle(id) {
    const res = await Network.get('https://site/book/' + id);
    return res.json().title + '|' + this.config.lang;
  }
  async download() {
    const res = await Network.getBytes('https://site/a.bin');
    return Array.from(res.bytes());
  }
  async postJson(payload) {
    const res = await Network.post('https://site/api', { json: payload });
    return res.status;
  }
  async remember(key, value) {
    await this.saveData(key, value);
    return this.loadData(key);
  }
  async whoAmI() { return this.account ? this.account.name : null; }
  async fail() { throw SourceError.loginRequired('token 过期'); }
  async talk() { console.log('hello', { a: 1 }); console.warn('小心'); return 1; }
  async visitTwice() {
    await this.loadData('first');
    await this.loadData('second');
    return 'done';
  }
  async takeTime() {
    await new Promise((resolve) => setTimeout(resolve, 400));
    return 'done';
  }
  markVisited() { this.visited = true; }
  hasVisited() { return this.visited === true; }
}
registerSource(Sample);
''';

/// 假宿主：[responder] 负责回答 HTTP 请求，[failingOp] 指定处理哪个桥请求时要抛异常。
class _FakeHost {
  _FakeHost({this.responder, this.failingOp});

  Map<String, Object?> Function(Map<String, dynamic> request)? responder;
  String? failingOp;

  final requests = <Map<String, dynamic>>[];
  final ops = <String>[];
  final logs = <Map<String, dynamic>>[];
  final data = <String, Object?>{};
  int active = 0;
  int maxActive = 0;

  Future<String?> bridge(Map<String, dynamic> message) async {
    final op = message['op'] as String;
    ops.add(op);
    active++;
    if (active > maxActive) maxActive = active;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (op == failingOp) throw StateError('宿主出错了');
      switch (op) {
        case 'http':
          final request = message['request'] as Map<String, dynamic>;
          requests.add(request);
          final result = responder?.call(request) ?? {'status': 200, 'headers': {}, 'body': ''};
          // 与真实宿主一致：网络层失败放在顶层 failure，成功放在顶层 response。
          return jsonEncode(
            result.containsKey('failure') ? {'failure': result['failure']} : {'response': result},
          );
        case 'log':
          logs.add(message);
          return 'null';
        case 'getData':
          return jsonEncode(data[message['key']]);
        case 'setData':
          data[message['key'] as String] = message['value'];
          return 'true';
        default:
          throw UnsupportedError('测试里没实现桥请求：$op');
      }
    } finally {
      active--;
    }
  }
}

String get _prelude => File('assets/source_sdk/prelude.js').readAsStringSync();

void main() {
  setUpAll(ensureEngineNativeLibrary);

  group('SourceRuntime', () {
    late _FakeHost host;
    late SourceRuntime runtime;
    late List<String> warnings;
    late int enginesCreated;

    SourceRuntime create({String source = _source, Duration timeout = const Duration(seconds: 30)}) {
      runtime = SourceRuntime(
        prelude: _prelude,
        sourceCode: source,
        createEngine: (bridge, onWarning) {
          enginesCreated++;
          return FlutterJsEngine(bridge: bridge, onWarning: onWarning);
        },
        bridge: host.bridge,
        onWarning: warnings.add,
        defaultTimeout: timeout,
      );
      return runtime;
    }

    setUp(() {
      host = _FakeHost();
      warnings = [];
      enginesCreated = 0;
    });
    tearDown(() => runtime.dispose());

    test('加载是惰性的：构造时不建引擎，第一次调用才建', () async {
      create();
      expect(runtime.isLoaded, false);
      expect(enginesCreated, 0);
      await runtime.describe();
      expect(runtime.isLoaded, true);
      expect(enginesCreated, 1);
      // 之后的调用复用同一个引擎
      await runtime.invoke('whoAmI', []);
      expect(enginesCreated, 1);
    });

    test('describe 列出源声明的各个区块', () async {
      create();
      final described = await runtime.describe();
      // 值为 undefined 的字段（这里是 objectType）在过 JSON 时会被丢掉。
      expect(described['explore'], [
        {'index': 0, 'title': '最近更新', 'hasLoad': true},
      ]);
      expect((described['comic'] as Map)['loadInfo'], true);
      expect((described['comic'])['resolvePage'], isNull);
      expect(((described['settings'] as Map)['lang'] as Map)['default'], 'zh');
      expect(described['tracking'], isNull);
    });

    test('调用结果经 JSON 往返后与脚本返回的一致，undefined 字段被丢掉', () async {
      create();
      final page = await runtime.invoke('explore.0.load', [2]) as Map;
      expect(page['maxPage'], 3);
      expect(page['comics'], [
        {'id': 'a', 'title': 'A'},
      ]);
      final pages = await runtime.invoke('comic.loadPages', ['x', 'c1']) as List;
      expect(pages.single, {
        'index': 0,
        'url': 'https://img/0.jpg',
        'headers': {'referer': 'https://site/'},
      });
    });

    test('Network 请求经宿主发出，并把设置值带给脚本', () async {
      host = _FakeHost(
        responder: (request) => {'status': 200, 'headers': {}, 'body': '{"title":"海贼王"}'},
      );
      create();
      final result = await runtime.invoke(
        'fetchTitle',
        ['1'],
        context: const SourceCallContext(config: {'lang': 'zh'}),
      );
      expect(result, '海贼王|zh');
      expect(host.requests.single['method'], 'GET');
      expect(host.requests.single['url'], 'https://site/book/1');

      await runtime.invoke('postJson', [
        {'a': 1},
      ]);
      expect(host.requests.last['method'], 'POST');
      expect(host.requests.last['headers'], {'content-type': 'application/json'});
      expect(host.requests.last['body'], '{"a":1}');
    });

    test('每次调用都会刷新 config 和 account 上下文', () async {
      create();
      expect(await runtime.invoke('whoAmI', []), isNull);
      expect(
        await runtime.invoke('whoAmI', [], context: const SourceCallContext(account: {'name': 'miku'})),
        'miku',
      );
    });

    test('二进制内容以 base64 过桥，脚本拿到的是字节数组', () async {
      host = _FakeHost(
        responder: (request) => {'status': 200, 'headers': {}, 'bytes': base64Encode([0, 1, 2, 250, 255])},
      );
      create();
      expect(await runtime.invoke('download', []), [0, 1, 2, 250, 255]);
      expect(host.requests.single['responseType'], 'bytes');
    });

    test('源私有存储经宿主持久化', () async {
      create();
      final value = await runtime.invoke('remember', ['token', {'t': 'abc', 'n': 1}]);
      expect(value, {'t': 'abc', 'n': 1});
      expect(host.data['token'], {'t': 'abc', 'n': 1});
    });

    test('console 输出经桥转给宿主', () async {
      create();
      expect(await runtime.invoke('talk', []), 1);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(host.logs.map((log) => '${log['level']}: ${log['text']}'), [
        'info: hello {"a":1}',
        'warn: 小心',
      ]);
    });

    test('网络层失败映射成 network 类型的 SourceException', () async {
      host = _FakeHost(
        responder: (request) => {
          'failure': {'kind': 'timeout', 'message': '连接超时'},
        },
      );
      create();
      await expectLater(
        runtime.invoke('fetchTitle', ['1']),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'network')
              .having((error) => error.message, 'message', '连接超时'),
        ),
      );
    });

    test('源自己抛的 loginRequired 错误保留类型', () async {
      create();
      await expectLater(
        runtime.invoke('fail', []),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'loginRequired')
              .having((error) => error.isLoginRequired, 'isLoginRequired', true)
              .having((error) => error.message, 'message', 'token 过期'),
        ),
      );
    });

    test('源没有实现的方法报 notImplemented', () async {
      create();
      await expectLater(
        runtime.invoke('tracking.search', ['x']),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'notImplemented')
              .having((error) => error.message, 'message', contains('源没有实现')),
        ),
      );
    });

    test('源脚本的语法错误报 engine 类型，调用不会再往下走', () async {
      create(source: 'class Sample extends Source {');
      await expectLater(
        runtime.describe(),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'engine')
              .having((error) => error.message, 'message', contains('SyntaxError')),
        ),
      );
      expect(runtime.isLoaded, false);
      expect(host.ops, isEmpty);
    });

    test('源脚本没有调用 registerSource 时给出明确的错误', () async {
      create(source: 'class Nothing {}');
      await expectLater(
        runtime.invoke('whoAmI', []),
        throwsA(
          isA<SourceException>().having((error) => error.message, 'message', contains('registerSource')),
        ),
      );
    });

    test('宿主处理桥请求时出异常，报 host 类型并带上原因', () async {
      host = _FakeHost(failingOp: 'getData');
      create();
      await expectLater(
        runtime.invoke('visitTwice', []),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'host')
              .having((error) => error.message, 'message', contains('宿主出错了')),
        ),
      );
    });

    test('同一个源的调用串行执行，不会同时跑两个', () async {
      create();
      await Future.wait([
        runtime.invoke('visitTwice', []),
        runtime.invoke('visitTwice', []),
        runtime.invoke('visitTwice', []),
      ]);
      expect(host.maxActive, 1);
      expect(host.ops, ['getData', 'getData', 'getData', 'getData', 'getData', 'getData']);
    });

    test('前一个调用失败不会卡住后面的调用', () async {
      create();
      await expectLater(runtime.invoke('fail', []), throwsA(isA<SourceException>()));
      expect(await runtime.invoke('whoAmI', [], context: const SourceCallContext(account: {'name': 'n'})), 'n');
    });

    test('超时后丢弃引擎，下次调用重新加载（实例状态随之清空）', () async {
      create(timeout: const Duration(milliseconds: 150));
      await runtime.invoke('markVisited', []);
      expect(await runtime.invoke('hasVisited', []), true);
      expect(runtime.isLoaded, true);

      await expectLater(
        runtime.invoke('takeTime', []),
        throwsA(
          isA<SourceException>()
              .having((error) => error.kind, 'kind', 'timeout')
              .having((error) => error.message, 'message', '脚本执行超时'),
        ),
      );
      expect(runtime.isLoaded, false);

      expect(await runtime.invoke('hasVisited', []), false);
      expect(enginesCreated, 2);
    });

    test('释放后不能再调用', () async {
      create();
      runtime.dispose();
      await expectLater(runtime.describe(), throwsStateError);
    });
  });
}
