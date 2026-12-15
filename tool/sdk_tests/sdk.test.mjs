// SDK 预置脚本自身的测试。运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { createFakeHost, createRuntime, sampleSource } from './harness.mjs';

function setup(responder, source = sampleSource) {
  const host = createFakeHost(responder);
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(source);
  return { host, runtime };
}

const ok = (body = '') => ({ status: 200, headers: {}, body });

test('SDK v1 旧入口和新入口共用注册的源与宿主存储', async () => {
  const { runtime } = setup();
  assert.equal(runtime.eval('__mf === __hako && __mf_bridge === __hako_bridge'), true);
  await runtime.eval(`__mf_bridge(JSON.stringify({ op: 'setData', key: 'old', value: 7 }))`);
  assert.equal(await runtime.eval(`__mf.invoke('loadData', '["old"]', '{}')`), 7);
  assert.equal(await runtime.invoke('loadData', ['old']), 7);
});

test('describe 列出声明式区块，函数位置用 true 标记', () => {
  const { runtime } = setup(() => ok());
  const described = runtime.describe();
  assert.equal(described.explore.length, 1);
  assert.equal(described.explore[0].title, '最近更新');
  assert.equal(described.explore[0].hasLoad, true);
  assert.equal(described.search.optionList[0].default, 'hot');
  assert.equal(described.comic.loadInfo, true);
  assert.equal(described.comic.resolvePage, undefined);
  assert.equal(described.settings.lang.default, 'zh');
  assert.equal(described.tracking, null);
  assert.equal(described.login, null);
});

test('模型会丢掉值为 undefined 的字段', async () => {
  const { runtime } = setup(() => ok());
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.deepEqual(page.comics[0], { id: 'a', title: 'A' });
});

test('invoke 能找到嵌套在数组里的加载函数', async () => {
  const { runtime } = setup(() => ok());
  assert.equal((await runtime.invoke('explore.0.load', [2])).maxPage, 3);
});

test('源没有实现的方法报出可读的错误', async () => {
  const { runtime } = setup(() => ok());
  await assert.rejects(() => runtime.invoke('tracking.search', ['x']), /源没有实现/);
});

test('Network.get 发出 GET 并能解析 JSON', async () => {
  let seen;
  const { runtime } = setup((request) => {
    seen = request;
    return { status: 200, headers: { 'content-type': 'application/json' }, body: '{"title":"海贼王"}' };
  });
  assert.equal(await runtime.invoke('fetchTitle', ['1'], { config: { lang: 'zh' } }), '海贼王|zh');
  assert.equal(seen.method, 'GET');
  assert.equal(seen.url, 'https://site/book/1');
  assert.equal(seen.responseType, 'text');
});

test('每次调用都会刷新 settings 和 account 上下文', async () => {
  const { runtime } = setup(() => ok());
  assert.equal(await runtime.invoke('whoAmI', [], { account: null }), null);
  assert.equal(await runtime.invoke('whoAmI', [], { account: { name: 'miku' } }), 'miku');
});

test('Network.post 传 { json } 时自动设置 content-type 并序列化', async () => {
  let seen;
  const { runtime } = setup((request) => {
    seen = request;
    return { status: 201, headers: {}, body: '' };
  });
  assert.equal(await runtime.invoke('postJson', [{ a: 1 }]), 201);
  assert.equal(seen.method, 'POST');
  assert.equal(seen.headers['content-type'], 'application/json');
  assert.equal(seen.body, '{"a":1}');
});

test('Network.post 传 { form } 时按表单编码', async () => {
  let seen;
  const { runtime } = setup((request) => {
    seen = request;
    return ok();
  }, `
    class F extends Source {
      async go() { return (await Network.post('https://site/f', { form: { q: '一 话', p: 2 } })).status; }
    }
    registerSource(F);
  `);
  assert.equal(await runtime.invoke('go'), 200);
  assert.equal(seen.headers['content-type'], 'application/x-www-form-urlencoded');
  assert.equal(seen.body, 'q=' + encodeURIComponent('一 话') + '&p=2');
});

test('已显式给出的 content-type 不会被覆盖', async () => {
  let seen;
  const { runtime } = setup((request) => {
    seen = request;
    return ok();
  }, `
    class C extends Source {
      async go() { return (await Network.post('https://site/c', { json: { a: 1 } }, { 'Content-Type': 'text/plain' })).status; }
    }
    registerSource(C);
  `);
  await runtime.invoke('go');
  assert.equal(seen.headers['Content-Type'], 'text/plain');
});

test('getBytes 返回的二进制内容与宿主给出的一致', async () => {
  const expected = [0, 1, 2, 250, 251, 252, 253, 254, 255];
  const base64 = Buffer.from(expected).toString('base64');
  const { runtime } = setup(() => ({ status: 200, headers: {}, bytes: base64 }));
  assert.deepEqual(await runtime.invoke('download'), expected);
});

test('中文经 text 响应往返不乱码', async () => {
  const text = '漫画 & <b>标签</b> 😀';
  const { runtime } = setup(() => ok(text), `
    class T extends Source { async go() { return (await Network.get('https://site/')).text(); } }
    registerSource(T);
  `);
  assert.equal(await runtime.invoke('go'), text);
});

test('网络层失败时抛出 network 类型的 SourceError', async () => {
  const { runtime } = setup(() => ({ failure: { kind: 'timeout', message: '连接超时' } }));
  await assert.rejects(() => runtime.invoke('fetchTitle', ['1']), (error) => {
    assert.equal(error.name, 'SourceError');
    assert.equal(error.kind, 'network');
    assert.equal(error.message, '连接超时');
    return true;
  });
});

test('HTTP 非 2xx 不抛异常，由源自己判断状态码', async () => {
  const { runtime } = setup(() => ({ status: 404, headers: {}, body: 'not found' }));
  assert.equal(await runtime.invoke('postJson', [{}]), 404);
});

test('源自己抛出的错误保留 message 和 kind', async () => {
  const { runtime } = setup(() => ok());
  await assert.rejects(() => runtime.invoke('fail'), (error) => {
    assert.equal(error.name, 'SourceError');
    assert.equal(error.kind, 'loginRequired');
    assert.equal(error.message, 'token 过期');
    return true;
  });
});

test('saveData / loadData 经过宿主持久化', async () => {
  const { runtime, host } = setup(() => ok());
  const value = await runtime.invoke('remember', ['token', { t: 'abc', n: 1 }]);
  assert.deepEqual(value, { t: 'abc', n: 1 });
  assert.deepEqual(host.data.get('token'), { t: 'abc', n: 1 });
});

test('saveAccount 更新上下文并通知宿主', async () => {
  const host = createFakeHost();
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(`
    class A extends Source {
      async login() { await this.saveAccount({ token: 'x', name: 'n' }); return this.isLogged; }
    }
    registerSource(A);
  `);
  assert.equal(await runtime.invoke('login', [], { account: null }), true);
  assert.deepEqual(host.state.account, { token: 'x', name: 'n' });
});

test('console 输出经由桥转发给宿主', async () => {
  const host = createFakeHost();
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(`
    class L extends Source {
      async talk() { console.log('hello', { a: 1 }, new Error('boom')); console.warn('careful'); }
    }
    registerSource(L);
  `);
  await runtime.invoke('talk');
  // 日志转发是“发后不管”，等一轮事件循环让桥的 Promise 落地。
  await new Promise((resolve) => setImmediate(resolve));
  const logs = host.calls.filter((call) => call.op === 'log');
  assert.ok(
    logs.some((log) => log.level === 'info' && log.text === 'hello {"a":1} Error: boom'),
    '应该收到 info 日志：' + JSON.stringify(logs),
  );
  assert.ok(logs.some((log) => log.level === 'warn' && log.text === 'careful'));
});

test('fetch 是 Network.request 的 Fetch 风格别名', async () => {
  let seen;
  const host = createFakeHost((request) => {
    seen = request;
    return ok('{"ok":true}');
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(`
    class Fx extends Source {
      async go() {
        const res = await fetch('https://site/x', { method: 'POST', headers: { 'x-a': '1' }, body: 'raw' });
        return [res.ok, res.status, res.json().ok];
      }
    }
    registerSource(Fx);
  `);
  assert.deepEqual(await runtime.invoke('go'), [true, 200, true]);
  assert.equal(seen.method, 'POST');
  assert.equal(seen.headers['x-a'], '1');
  assert.equal(seen.body, 'raw');
});

test('源脚本没有登记类时给出明确错误', async () => {
  const host = createFakeHost();
  const runtime = createRuntime(host.bridge);
  runtime.loadSource('class Nothing {}');
  await assert.rejects(() => runtime.invoke('go'), /没有调用 registerSource/);
});
