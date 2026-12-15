import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/source/engine/flutter_js_engine.dart';
import 'package:hako/source/engine/js_engine.dart';

import '../../support/native_engine.dart';

// 这些测试在 Windows 上用 flutter_js 自带的 quickjs_c_bridge.dll 跑的是真引擎，
// 和 Android 走的是同一条 dart:ffi 路径。

/// 最小版本的 SourceError。预置脚本里有正式的，这里只测引擎，所以先补一个。
const _sourceError = r'''
  globalThis.SourceError = class SourceError extends Error {
    constructor(message, kind) {
      super(message);
      this.name = 'SourceError';
      this.kind = kind || 'generic';
    }
  };
''';

/// 把 [body] 包成一个返回 JSON 文本的异步表达式，和 SourceRuntime 拼表达式的做法一致。
String _json(String body) => '(async function () { $body })()';

void main() {
  setUpAll(ensureEngineNativeLibrary);

  group('FlutterJsEngine', () {
    late FlutterJsEngine engine;
    late List<String> warnings;

    /// [bridge] 收到的是桥请求里的 op 名。
    FlutterJsEngine create(Future<String?> Function(String op) bridge) {
      engine = FlutterJsEngine(
        bridge: (message) => bridge(message['op'] as String),
        onWarning: warnings.add,
      )..eval(_sourceError);
      engine.eval(r'''
        globalThis.ask = async function (payload) {
          return JSON.parse(await globalThis.__hako_bridge(JSON.stringify(payload)));
        };
      ''');
      return engine;
    }

    setUp(() => warnings = []);
    tearDown(() => engine.dispose());

    test('旧脚本仍能通过兼容别名调用同一座桥', () async {
      engine = create((op) async => jsonEncode(op));
      final result = await engine.evalJson(_json(r'''
        const reply = await __mf_bridge(JSON.stringify({ op: 'legacy' }));
        return JSON.stringify([
          JSON.parse(reply),
          __mf_bridge === __hako_bridge,
          __mf_host_send === __hako_host_send,
          __mf_host_settle === __hako_host_settle
        ]);
      '''));
      expect(result, <Object>['legacy', true, true, true]);
    });

    test('桥请求异步办完后结果能回到脚本', () async {
      final seen = <String>[];
      engine = create((op) async {
        seen.add(op);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return jsonEncode({'echo': op, 'text': '中文😀'});
      });
      final result = await engine.evalJson(_json(r'''
        var reply = await globalThis.ask({ op: 'hello' });
        return JSON.stringify({ reply: reply, ok: true });
      '''));
      expect(result, {
        'reply': {'echo': 'hello', 'text': '中文😀'},
        'ok': true,
      });
      expect(seen, ['hello']);
    });

    test('同时发出的多个桥请求，结果各回各家', () async {
      engine = create((op) async {
        await Future<void>.delayed(Duration(milliseconds: op == 'slow' ? 120 : 5));
        return jsonEncode(op);
      });
      final result = await engine.evalJson(_json(r'''
        var pair = await Promise.all([
          globalThis.ask({ op: 'slow' }),
          globalThis.ask({ op: 'fast' }),
        ]);
        return JSON.stringify(pair);
      '''));
      expect(result, ['slow', 'fast']);
    });

    test('一条链上先后发出 5 个桥请求，结果按顺序拼起来', () async {
      engine = create((op) async => jsonEncode(op.toUpperCase()));
      final result = await engine.evalJson(_json(r'''
        var out = '';
        for (var i = 0; i < 5; i++) out += await globalThis.ask({ op: 'q' + i });
        return JSON.stringify(out);
      '''));
      expect(result, 'Q0Q1Q2Q3Q4');
    });

    test('宿主处理桥请求时抛了异常，脚本拿到 host 类型的错误', () async {
      engine = create((op) async => throw StateError('数据库坏了'));
      final result = await engine.evalJson(_json(r'''
        try {
          await globalThis.ask({ op: 'boom' });
          return JSON.stringify('没有报错');
        } catch (error) {
          return JSON.stringify(error.name + '|' + error.kind + '|' + error.message);
        }
      '''));
      expect(result, 'SourceError|host|Bad state: 数据库坏了');
    });

    test('不经过桥的 await 也能继续往下跑', () async {
      engine = create((op) async => null);
      final result = await engine.evalJson(
        _json('var a = await 1; var b = await Promise.resolve(2); return JSON.stringify(a + b);'),
      );
      expect(result, 3);
    });

    test('setTimeout 之后的代码也能继续', () async {
      engine = create((op) async => null);
      final result = await engine.evalJson(
        _json('await new Promise(function (resolve) { setTimeout(resolve, 120); }); return JSON.stringify("等到了");'),
      );
      expect(result, '等到了');
    });

    test('表达式没返回 Promise 时直接按 JSON 文本解析', () async {
      engine = create((op) async => null);
      final result = await engine.evalJson('JSON.stringify({ a: 1, b: [true, null] })');
      expect(result, {
        'a': 1,
        'b': [true, null],
      });
    });

    test('语法错误带着出错位置抛出，而且不会弄坏引擎', () async {
      engine = create((op) async => null);
      expect(() => engine.eval('function ( {'), throwsA(isA<JsEngineException>()));
      expect(await engine.evalJson('JSON.stringify(1 + 1)'), 2);
    });

    test('脚本里未捕获的异常原样抛给调用方', () async {
      engine = create((op) async => null);
      // 异步路径上 flutter_js 把拒绝原因按 String(error) 转交，所以带着错误类型的前缀。
      await expectLater(
        engine.evalJson(_json("await null; throw new Error('炸了');")),
        throwsA(isA<JsEngineException>().having((error) => error.message, 'message', 'Error: 炸了')),
      );
      expect(await engine.evalJson('JSON.stringify("还活着")'), '还活着');
    });

    test('等待超过上限时抛 JsEngineTimeout', () async {
      engine = create((op) async => null);
      await expectLater(
        engine.evalJson(
          _json('await new Promise(function () {});'),
          timeout: const Duration(milliseconds: 150),
        ),
        throwsA(isA<JsEngineTimeout>()),
      );
    });

    test('深递归变成脚本报错，而不是让进程崩溃', () async {
      engine = create((op) async => null);
      await expectLater(
        engine.evalJson(_json('return JSON.stringify((function f(n) { return f(n + 1); })(0));')),
        throwsA(
          isA<JsEngineException>().having(
            (error) => error.message,
            'message',
            contains('stack overflow'),
          ),
        ),
      );
      expect(await engine.evalJson('JSON.stringify("还活着")'), '还活着');
    });

    test('大负载（一百万个汉字）能完整往返', () async {
      final text = '漫画' * 500000;
      engine = create((op) async => jsonEncode({'text': text}));
      final result = await engine.evalJson(_json(r'''
        var reply = await globalThis.ask({ op: 'big' });
        return JSON.stringify({
          length: reply.text.length,
          head: reply.text.slice(0, 2),
          tail: reply.text.slice(-2),
        });
      '''));
      expect(result, {'length': 1000000, 'head': '漫画', 'tail': '漫画'});
    });

    test('等待结果期间释放引擎，等待以错误结束，迟到的结果被忽略', () async {
      final gate = Completer<String?>();
      engine = create((op) => gate.future);
      final pending = engine.evalJson(
        _json("return JSON.stringify(await globalThis.ask({ op: 'hang' }));"),
      );
      engine.dispose();
      await expectLater(pending, throwsA(isA<JsEngineException>()));
      gate.complete('null');
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });

    test('脚本里没人处理的 Promise 拒绝会作为警告报出来', () async {
      engine = create((op) async => null);
      await engine.evalJson(
        _json("Promise.reject(new Error('没人接')); await Promise.resolve(); return JSON.stringify(1);"),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(warnings.single, contains('没人接'));
    });

    test('源脚本的写法（类字段、可选链、展开、模板字符串）在这个引擎上可用', () async {
      engine = create((op) async => jsonEncode({'title': '海贼王'}));
      engine.eval(r'''
        globalThis.Demo = class Demo {
          explore = [{ title: '最近更新', load: async (page) => ({ comics: [], maxPage: 3 }) }]
          static version = 1
          async title() {
            const { title } = await globalThis.ask({ op: 't' });
            return `《${title}》`;
          }
          pick() { const first = this.explore?.[0]?.title ?? '没有'; return [...first].join(''); }
        };
      ''');
      final result = await engine.evalJson(
        '(async function () { return JSON.stringify([await new globalThis.Demo().title(), globalThis.Demo.version, (await new globalThis.Demo().explore[0].load(1)).maxPage, new globalThis.Demo().pick()]); })()',
      );
      expect(result, ['《海贼王》', 1, 3, '最近更新']);
    });
  });
}
