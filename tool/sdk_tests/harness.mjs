// 源 SDK 的测试夹具：在 Node 的 vm 里加载预置脚本，并用一个“假宿主”顶替 Dart 侧。
// 真实的 Dart↔JS 桥接在应用里测，这里只验证 SDK 和内容源脚本自身的逻辑。

import fs from 'node:fs';
import vm from 'node:vm';

const preludePath = new URL('../../assets/source_sdk/prelude.js', import.meta.url);

/** 创建一个加载了 SDK 的独立 JS 上下文。 */
export function createRuntime(bridge) {
  const context = vm.createContext({
    __hako_bridge: bridge,
    console,
  });
  vm.runInContext(fs.readFileSync(preludePath, 'utf8'), context, {
    filename: 'prelude.js',
  });
  return {
    context,
    /** 加载一个内容源脚本（例如 main.js）。 */
    loadSource(code, filename = 'main.js') {
      vm.runInContext(code, context, { filename });
    },
    /** 在上下文里求值。 */
    eval(code) {
      return vm.runInContext(code, context);
    },
    /** 调用源方法，与 Dart 侧的调用方式一致：参数和上下文走 JSON 字符串，
        返回值也会像真实链路一样经过一次 JSON 往返。 */
    async invoke(path, args = [], contextInfo = {}) {
      const invokeFn = vm.runInContext('globalThis.__hako.invoke', context);
      const result = await invokeFn(path, JSON.stringify(args), JSON.stringify(contextInfo));
      return JSON.parse(JSON.stringify(result === undefined ? null : result));
    },
    describe() {
      return JSON.parse(JSON.stringify(vm.runInContext('globalThis.__hako.describe()', context)));
    },
  };
}

/**
 * 假宿主。[responder] 负责回答 HTTP 请求，收到请求对象、返回响应对象：
 *   { status, headers, body } 或 { status, headers, bytes } 或 { failure: {...} }
 */
export function createFakeHost(responder = () => ({ status: 200, headers: {}, body: '' })) {
  const calls = [];
  const logs = [];
  const data = new Map();
  const settings = new Map();
  const state = { account: null };
  const imageHeaders = new Map();

  async function bridge(json) {
    const message = JSON.parse(json);
    calls.push(message);
    switch (message.op) {
      case 'log':
        logs.push(message);
        return 'null';
      case 'http': {
        const result = await responder(message.request);
        // 与真实宿主一致：网络层失败放在顶层 failure，成功放在顶层 response。
        return JSON.stringify(result.failure ? { failure: result.failure } : { response: result });
      }
      case 'getData':
        return JSON.stringify(data.has(message.key) ? data.get(message.key) : null);
      case 'setData':
        data.set(message.key, message.value);
        return 'true';
      case 'deleteData':
        data.delete(message.key);
        return 'true';
      case 'getSetting':
        return JSON.stringify(settings.has(message.key) ? settings.get(message.key) : null);
      case 'setSetting':
        settings.set(message.key, message.value);
        return 'true';
      case 'saveAccount':
        state.account = message.data;
        return 'true';
      case 'setImageHeaders':
        if (message.headers && Object.keys(message.headers).length) imageHeaders.set(message.prefix, message.headers);
        else imageHeaders.delete(message.prefix);
        return 'true';
      case 'setCookies':
      case 'getCookies':
        return JSON.stringify({ cookies: [] });
      default:
        throw new Error('未知的桥接操作：' + message.op);
    }
  }

  return { bridge, calls, logs, data, settings, state, imageHeaders };
}

/** 一个最简单的示例源，供 SDK 自身的测试使用。 */
export const sampleSource = `
class Sample extends Source {
  explore = [{ title: '最近更新', load: async (page) => ({ comics: [new Comic({ id: 'a', title: 'A', cover: undefined })], maxPage: 3 }) }]
  search = { optionList: [{ type: 'select', label: '排序', options: ['hot-热门', 'new-最新'], default: 'hot' }], load: async (keyword, options, page) => ({ comics: [] }) }
  comic = {
    loadInfo: async (id) => new ComicDetails({ title: 'T', chapters: [new Chapter({ id: 'c1', title: '第1话' })] }),
    loadPages: async (comicId, chapterId) => [new Page({ index: 0, url: 'https://img/0.jpg', headers: { referer: 'https://site/' } })],
  }
  settings = { lang: { title: '语言', type: 'select', options: [{ value: 'zh', text: '中文' }], default: 'zh' } }
  async fetchTitle(id) { const res = await Network.get('https://site/book/' + id); return res.json().title + '|' + this.config.lang; }
  async postJson(payload) { const res = await Network.post('https://site/api', { json: payload }); return res.status; }
  async download() { const res = await Network.getBytes('https://site/a.bin'); return Array.from(res.bytes()); }
  async remember(key, value) { await this.saveData(key, value); return this.loadData(key); }
  async whoAmI() { return this.account ? this.account.name : null; }
  async fail() { throw SourceError.loginRequired('token 过期'); }
}
registerSource(Sample);
`;
