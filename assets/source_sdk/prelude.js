/*
 * Hako Source SDK v1
 *
 * 每个内容源脚本执行之前，宿主都会先注入这段代码。
 * 它提供三样东西：
 *   1. 数据模型和错误类型（Comic / ComicDetails / Chapter / Page / SourceError）
 *   2. 宿主能力的 JS 封装（Network / fetch / 持久化 / 日志）
 *   3. Source 基类和源的注册、调用入口
 *
 * 宿主必须先提供一个全局函数：
 *   globalThis.__hako_bridge(payloadJson: string) -> Promise<string>
 * 参数和返回值都是 JSON 字符串，这样换成别的 JS 引擎时只需要重写这一个函数。
 */
(function (global) {
  'use strict';

  // 兼容只提供旧桥的宿主，以及直接调用旧桥的 SDK v1 脚本。
  if (!global.__hako_bridge) global.__hako_bridge = global.__mf_bridge;
  if (!global.__mf_bridge) global.__mf_bridge = global.__hako_bridge;

  // ─────────────── 错误类型 ───────────────

  class SourceError extends Error {
    constructor(message, kind) {
      super(message);
      this.name = 'SourceError';
      this.kind = kind || 'generic';
    }

    /** 需要登录（或登录已过期）。宿主会提示用户登录，并在成功后重试一次。 */
    static loginRequired(message) {
      return new SourceError(message || '该操作需要登录', 'loginRequired');
    }

    /** 网络层面的失败：超时、连不上、代理不通等。 */
    static network(message) {
      return new SourceError(message || '网络请求失败', 'network');
    }

    /** 站点结构变了，解析不出来。 */
    static parse(message) {
      return new SourceError(message || '解析失败，站点结构可能已经变化', 'parse');
    }
  }

  // ─────────────── 数据模型 ───────────────
  // 这些类只是“去掉 undefined 字段的普通对象”，最终以 JSON 形式交给宿主解析。

  function plain(data) {
    if (data === undefined || data === null) return {};
    const out = {};
    for (const key of Object.keys(data)) {
      if (data[key] !== undefined) out[key] = data[key];
    }
    return out;
  }

  class Comic {
    constructor(data) {
      Object.assign(this, plain(data));
    }
  }
  class ComicDetails {
    constructor(data) {
      Object.assign(this, plain(data));
    }
  }
  class Chapter {
    constructor(data) {
      Object.assign(this, plain(data));
    }
  }
  class Page {
    constructor(data) {
      Object.assign(this, plain(data));
    }
  }
  class TrackSearchItem {
    constructor(data) {
      Object.assign(this, plain(data));
    }
  }

  // ─────────────── 编码工具 ───────────────

  const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  const B64_LOOKUP = {};
  for (let i = 0; i < B64.length; i++) B64_LOOKUP[B64[i]] = i;

  function bytesToBase64(bytes) {
    let out = '';
    for (let i = 0; i < bytes.length; i += 3) {
      const b0 = bytes[i];
      const b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
      const b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
      out += B64[b0 >> 2] + B64[((b0 & 3) << 4) | (b1 >> 4)];
      out += i + 1 < bytes.length ? B64[((b1 & 15) << 2) | (b2 >> 6)] : '=';
      out += i + 2 < bytes.length ? B64[b2 & 63] : '=';
    }
    return out;
  }

  function base64ToBytes(text) {
    const clean = text.replace(/[^A-Za-z0-9+/]/g, '');
    const length = Math.floor((clean.length * 3) / 4);
    const bytes = new Uint8Array(length);
    let offset = 0;
    for (let i = 0; i < clean.length; i += 4) {
      const n =
        (B64_LOOKUP[clean[i]] << 18) |
        (B64_LOOKUP[clean[i + 1]] << 12) |
        ((B64_LOOKUP[clean[i + 2]] || 0) << 6) |
        (B64_LOOKUP[clean[i + 3]] || 0);
      if (offset < length) bytes[offset++] = (n >> 16) & 255;
      if (offset < length) bytes[offset++] = (n >> 8) & 255;
      if (offset < length) bytes[offset++] = n & 255;
    }
    return bytes;
  }

  function textToBytes(text) {
    const bytes = [];
    for (let i = 0; i < text.length; i++) {
      let code = text.charCodeAt(i);
      if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
        const low = text.charCodeAt(i + 1);
        if (low >= 0xdc00 && low <= 0xdfff) {
          code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
          i++;
        }
      }
      if (code < 0x80) {
        bytes.push(code);
      } else if (code < 0x800) {
        bytes.push(0xc0 | (code >> 6), 0x80 | (code & 63));
      } else if (code < 0x10000) {
        bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63));
      } else {
        bytes.push(
          0xf0 | (code >> 18),
          0x80 | ((code >> 12) & 63),
          0x80 | ((code >> 6) & 63),
          0x80 | (code & 63),
        );
      }
    }
    return new Uint8Array(bytes);
  }

  function bytesToText(bytes) {
    let out = '';
    for (let i = 0; i < bytes.length; ) {
      const b0 = bytes[i];
      let code;
      if (b0 < 0x80) {
        code = b0;
        i += 1;
      } else if (b0 < 0xe0) {
        code = ((b0 & 31) << 6) | (bytes[i + 1] & 63);
        i += 2;
      } else if (b0 < 0xf0) {
        code = ((b0 & 15) << 12) | ((bytes[i + 1] & 63) << 6) | (bytes[i + 2] & 63);
        i += 3;
      } else {
        code =
          ((b0 & 7) << 18) |
          ((bytes[i + 1] & 63) << 12) |
          ((bytes[i + 2] & 63) << 6) |
          (bytes[i + 3] & 63);
        i += 4;
      }
      if (code > 0xffff) {
        code -= 0x10000;
        out += String.fromCharCode(0xd800 + (code >> 10), 0xdc00 + (code & 0x3ff));
      } else {
        out += String.fromCharCode(code);
      }
    }
    return out;
  }

  function formEncode(form) {
    return Object.keys(form)
      .map(
        (key) =>
          encodeURIComponent(key) + '=' + encodeURIComponent(String(form[key])),
      )
      .join('&');
  }

  // ─────────────── 与宿主通信 ───────────────

  async function callHost(op, payload) {
    const raw = await global.__hako_bridge(
      JSON.stringify(Object.assign({ op: op }, payload || {})),
    );
    if (raw === undefined || raw === null || raw === '') return null;
    return JSON.parse(raw);
  }

  function formatValue(value) {
    if (typeof value === 'string') return value;
    if (value instanceof Error) {
      return (value.name || 'Error') + ': ' + value.message;
    }
    try {
      const json = JSON.stringify(value);
      return json === undefined ? String(value) : json;
    } catch (error) {
      return String(value);
    }
  }

  const nativeConsole = global.console;

  function emitLog(level, args) {
    const text = args.map(formatValue).join(' ');
    callHost('log', { level: level, text: text }).catch(function () {});
    if (nativeConsole && typeof nativeConsole[level] === 'function') {
      try {
        nativeConsole[level](text);
      } catch (error) {
        // 原生 console 不可用时忽略，日志已经通过桥发出了。
      }
    }
  }

  const console = {
    log: function () { emitLog('info', Array.prototype.slice.call(arguments)); },
    info: function () { emitLog('info', Array.prototype.slice.call(arguments)); },
    debug: function () { emitLog('debug', Array.prototype.slice.call(arguments)); },
    warn: function () { emitLog('warn', Array.prototype.slice.call(arguments)); },
    error: function () { emitLog('error', Array.prototype.slice.call(arguments)); },
  };

  /** 宿主 HTTP 响应。字段和方法的命名贴近 Fetch API，但不完全一致。 */
  class HostResponse {
    constructor(raw) {
      this.status = raw.status;
      this.ok = typeof raw.status === 'number' && raw.status >= 200 && raw.status < 300;
      this.url = raw.url;
      this.headers = raw.headers || {};
      this._text = typeof raw.body === 'string' ? raw.body : null;
      this._base64 = raw.bytes || null;
    }

    bytes() {
      if (this._base64) return base64ToBytes(this._base64);
      return textToBytes(this._text || '');
    }

    text() {
      if (this._text !== null) return this._text;
      return this._base64 ? bytesToText(base64ToBytes(this._base64)) : '';
    }

    json() {
      return JSON.parse(this.text());
    }

    arrayBuffer() {
      const bytes = this.bytes();
      return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    }
  }

  /** 发请求的统一入口。
   *
   * options:
   *   method        GET / POST / ...
   *   url           string
   *   headers       object
   *   body          string | Uint8Array | { json: object } | { form: object }
   *   responseType  'text'（默认）| 'bytes'
   *   redirect      'follow'（默认）| 'manual'
   *   timeout       秒数
   *   cookies       [{ name, value, domain?, path? }]，请求前先写入
   *
   * 网络层失败（超时、连不上）抛 SourceError；HTTP 非 2xx 不抛，由调用方看 status 处理。
   */
  async function httpRequest(options) {
    const headers = Object.assign({}, options.headers || {});
    const request = {
      method: String(options.method || 'GET').toUpperCase(),
      url: String(options.url),
      headers: headers,
      redirect: options.redirect || 'follow',
      responseType: options.responseType || 'text',
    };
    if (options.timeout) request.timeoutSeconds = options.timeout;
    if (options.cookies) request.cookies = options.cookies;

    const body = options.body;
    if (body !== undefined && body !== null) {
      if (typeof body === 'string') {
        request.body = body;
      } else if (body instanceof Uint8Array) {
        request.bodyBase64 = bytesToBase64(body);
      } else if (typeof body === 'object' && body.json !== undefined) {
        request.body = JSON.stringify(body.json);
        if (!hasHeader(headers, 'content-type')) {
          headers['content-type'] = 'application/json';
        }
      } else if (typeof body === 'object' && body.form !== undefined) {
        request.body = formEncode(body.form);
        if (!hasHeader(headers, 'content-type')) {
          headers['content-type'] = 'application/x-www-form-urlencoded';
        }
      } else {
        request.body = JSON.stringify(body);
        if (!hasHeader(headers, 'content-type')) {
          headers['content-type'] = 'application/json';
        }
      }
    }

    const result = await callHost('http', { request: request });
    if (result && result.failure) {
      throw SourceError.network(result.failure.message || '网络请求失败');
    }
    return new HostResponse((result && result.response) || {});
  }

  function hasHeader(headers, name) {
    const lower = name.toLowerCase();
    return Object.keys(headers).some((key) => key.toLowerCase() === lower);
  }

  /** 面向对象风格的网络接口。 */
  class Network {
    static request(options) {
      return httpRequest(options);
    }
    static get(url, headers) {
      return httpRequest({ method: 'GET', url: url, headers: headers });
    }
    static post(url, body, headers) {
      return httpRequest({ method: 'POST', url: url, headers: headers, body: body });
    }
    static put(url, body, headers) {
      return httpRequest({ method: 'PUT', url: url, headers: headers, body: body });
    }
    static patch(url, body, headers) {
      return httpRequest({ method: 'PATCH', url: url, headers: headers, body: body });
    }
    static delete(url, headers) {
      return httpRequest({ method: 'DELETE', url: url, headers: headers });
    }
    static getBytes(url, headers) {
      return httpRequest({ method: 'GET', url: url, headers: headers, responseType: 'bytes' });
    }
    static async setCookies(url, cookies) {
      await callHost('setCookies', { url: url, cookies: cookies });
    }
    static async getCookies(url) {
      const result = await callHost('getCookies', { url: url });
      return (result && result.cookies) || [];
    }
  }

  /** Fetch 风格的别名：`const res = await fetch(url, { method, headers, body })`。 */
  function fetch(url, init) {
    const options = Object.assign({ url: url }, init || {});
    options.method = options.method || 'GET';
    return httpRequest(options);
  }

  // ─────────────── Source 基类 ───────────────

  class Source {
    constructor() {
      this.__context = {};
    }

    /** 用户在设置页为这个源填写的值（对应 settings 声明块里的各个键）。
     * 声明块本身也叫 settings，所以值放在这个名字下，避免被同名字段遮蔽。 */
    get config() {
      return this.__context.config || {};
    }

    /** 当前登录账号的数据（源在登录时自己保存的结构）；未登录为 null。 */
    get account() {
      return this.__context.account || null;
    }

    get isLogged() {
      return !!this.__context.account;
    }

    /** 宿主信息：version / platform / locale。 */
    get app() {
      return this.__context.app || {};
    }

    // —— 源私有存储。值可以是任意能被 JSON 序列化的东西。 ——
    loadData(key) { return callHost('getData', { key: key }); }
    saveData(key, value) { return callHost('setData', { key: key, value: value }); }
    deleteData(key) { return callHost('deleteData', { key: key }); }

    // —— 用户设置（区别于上面由源自己维护的数据）。 ——
    loadSetting(key) { return callHost('getSetting', { key: key }); }
    saveSetting(key, value) { return callHost('setSetting', { key: key, value: value }); }

    /** 更新当前账号的数据并持久化，例如刷新了 token 之后。 */
    async saveAccount(data) {
      this.__context.account = data;
      await callHost('saveAccount', { data: data });
    }

    /** 封面和阅读图片由宿主直接下载，不经过脚本。图片要鉴权时用它登记请求头：
     * 地址以 prefix 开头的图片请求都会带上 headers。传空对象取消登记；退出登录时宿主会清掉。 */
    setImageHeaders(prefix, headers) {
      return callHost('setImageHeaders', { prefix: prefix, headers: headers || {} });
    }
  }

  // ─────────────── 源的注册与调用 ───────────────
  // 每个内容源独占一个 JS 上下文，所以这里只需要记一个类和一个实例。

  let registeredClass = null;
  let instance = null;

  /** 内容源脚本在最后调用它登记自己的类：`registerSource(MangaDex)`。 */
  function registerSource(sourceClass) {
    if (typeof sourceClass !== 'function') {
      throw new SourceError('registerSource 需要传入一个类', 'register');
    }
    registeredClass = sourceClass;
  }

  function currentInstance() {
    if (!instance) {
      if (!registeredClass) {
        throw new SourceError('源脚本没有调用 registerSource 登记自己', 'register');
      }
      instance = new registeredClass();
    }
    return instance;
  }

  /** 取出声明式区块里函数以外的部分。存在某个方法时用 true 标记。 */
  function pick(block, keys) {
    if (!block) return null;
    const out = {};
    for (const key of keys) {
      if (typeof block[key] === 'function') {
        out[key] = true;
      } else if (block[key] !== undefined) {
        out[key] = block[key];
      }
    }
    return out;
  }

  function describeOptions(optionList) {
    if (!optionList) return null;
    return optionList.map((option) => {
      // 字符串原样交给宿主，由宿主按“值-文字”拆开。
      if (typeof option === 'string') return option;
      const out = {};
      for (const key of Object.keys(option)) {
        if (typeof option[key] !== 'function') out[key] = option[key];
      }
      return out;
    });
  }

  /** 把声明式区块里“可以变成 JSON 的部分”抽出来，供宿主生成界面。 */
  function describe() {
    const source = currentInstance();
    const parts = Array.isArray(source.explore) ? source.explore : [];
    return {
      explore: parts.map((page, index) => ({
        index: index,
        title: page.title,
        objectType: page.objectType,
        hasLoad: typeof page.load === 'function',
      })),
      category: pick(source.category, ['title', 'parts', 'enableRankingPage']),
      categoryComics: source.categoryComics
        ? {
            optionList: describeOptions(source.categoryComics.optionList),
            hasLoad: typeof source.categoryComics.load === 'function',
            hasOptionLoader: typeof source.categoryComics.optionLoader === 'function',
            ranking: source.categoryComics.ranking
              ? { options: describeOptions(source.categoryComics.ranking.options), hasLoad: true }
              : null,
          }
        : null,
      search: source.search
        ? {
            optionList: describeOptions(source.search.optionList),
            hasLoad: typeof source.search.load === 'function',
            enableTagsSuggestions: !!source.search.enableTagsSuggestions,
          }
        : null,
      comic: pick(source.comic, [
        'loadInfo',
        'loadPages',
        'resolvePage',
        'onImageLoad',
        'loadThumbnails',
        'onClickTag',
        'link',
      ]),
      settings: source.settings || null,
      login: source.login
        ? {
            loginWithWebview: source.login.loginWithWebview
              ? pick(source.login.loginWithWebview, ['url', 'title', 'description'])
              : null,
            loginWithCookies: source.login.loginWithCookies
              ? {
                  fields: source.login.loginWithCookies.fields,
                  hasValidate: typeof source.login.loginWithCookies.validate === 'function',
                }
              : null,
            registerWebsite: source.login.registerWebsite || null,
          }
        : null,
      tracking: source.tracking
        ? {
            statuses: source.tracking.statuses || [],
            hasSearch: typeof source.tracking.search === 'function',
            hasPull: typeof source.tracking.pull === 'function',
            hasPush: typeof source.tracking.push === 'function',
          }
        : null,
    };
  }

  /** 宿主调用源方法的入口。[path] 形如 `comic.loadInfo` 或 `explore.0.load`。 */
  async function invoke(path, argsJson, contextJson) {
    const source = currentInstance();
    source.__context = contextJson ? JSON.parse(contextJson) : {};

    let target = source;
    let walked = [];
    for (const part of path.split('.')) {
      walked.push(part);
      if (target === null || target === undefined) {
        throw new SourceError('源没有实现：' + walked.join('.'), 'notImplemented');
      }
      target = target[part];
    }
    if (typeof target !== 'function') {
      throw new SourceError('源没有实现：' + path, 'notImplemented');
    }
    const result = await target.apply(source, argsJson ? JSON.parse(argsJson) : []);
    return result === undefined ? null : result;
  }

  global.__hako = {
    version: 1,
    registerSource: registerSource,
    describe: describe,
    invoke: invoke,
  };
  global.__mf = global.__hako;

  global.registerSource = registerSource;
  global.Source = Source;
  global.SourceError = SourceError;
  global.Comic = Comic;
  global.ComicDetails = ComicDetails;
  global.Chapter = Chapter;
  global.Page = Page;
  global.TrackSearchItem = TrackSearchItem;
  global.Network = Network;
  global.HostResponse = HostResponse;
  global.fetch = fetch;
  global.console = console;
})(typeof globalThis !== 'undefined' ? globalThis : this);
