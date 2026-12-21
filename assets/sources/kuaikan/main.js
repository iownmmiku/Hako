/*
 * 快看漫画内容源（Hako 内置）
 *
 * 快看是正版国漫和条漫平台，网页版国内可直连，免费章节不用登录。
 * - 筛选：GET /search/mini/topic/multi_filter?tag_id=&update_status={1 连载|2 完结}&pay_status={1 免费|2 付费}&sort=&page=&size=
 * - 搜索：GET /v1/search/topic?q=&since={偏移}&size=
 * - 详情和目录：GET /web/topic/{id}/
 * - 图片：GET /web/comic/{章节}/
 * 后两个是网页，数据在 window.__NUXT__ 里。那是一段会立即执行的脚本，这里只按字面量解析，不执行它。
 */

const SITE = 'https://www.kuaikanmanhua.com';
const PAGE_SIZE = 20;
// 图片地址带签名，有效期没有公开，按 20 分钟算，过期了重新取一次。
const IMAGE_TTL_MS = 20 * 60 * 1000;

const TAGS = [
  ['0', '全部'], ['20', '恋爱'], ['46', '古风'], ['77', '大女主'], ['80', '穿越'], ['74', '校园'], ['63', '玄幻'],
  ['52', '总裁'], ['65', '悬疑'], ['92', '非人类'], ['81', '恐怖'], ['68', '异能'], ['22', '奇幻'], ['86', '系统'],
  ['89', '重生'], ['91', '末世'], ['48', '都市'], ['67', '热血'], ['23', '剧情'], ['62', '萌系'], ['71', '搞笑'],
  ['85', '武侠'], ['54', '正能量'],
];

// ─────────────── __NUXT__ 字面量解析 ───────────────

// 页面有几百 KB，逐字符走在手机上太慢：用带 lastIndex 的正则直接跳到下一个要看的位置。
const WORD = /[A-Za-z0-9_$]+/y;
const NUMBER = /-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/y;
const BRACE_OR_QUOTE = /["{}]/g;
const PLAIN_STRING = /"[^"\\]*"/y;

/**
 * 解析 Nuxt 写进网页的数据：`(function(a,b){a.x=1;return {k:a}}(1,"t"))`。
 * 只认字面量、参数名和给参数补字段的赋值语句，遇到别的写法就报错。
 */
class NuxtReader {
  constructor(text) {
    this.text = text;
    this.pos = 0;
    this.scope = {};
  }

  static read(html) {
    const source = String(html || '');
    const marker = 'window.__NUXT__=';
    const at = source.indexOf(marker);
    if (at < 0) throw SourceError.parse('快看的页面里没有数据，站点结构可能已经变化');
    const end = source.indexOf('</script>', at);
    return new NuxtReader(source.slice(at + marker.length, end < 0 ? undefined : end)).program();
  }

  fail() {
    throw SourceError.parse('快看的页面数据解析失败，站点结构可能已经变化');
  }

  eat(token) {
    if (!this.text.startsWith(token, this.pos)) return false;
    this.pos += token.length;
    return true;
  }

  need(token) {
    if (!this.eat(token)) this.fail();
  }

  program() {
    if (!this.eat('(function(')) return this.value();
    const close = this.text.indexOf(')', this.pos);
    const names = this.text.slice(this.pos, close).split(',').filter((name) => !!name);
    const body = close + 1;
    if (this.text[body] !== '{') this.fail();
    // 实参写在函数体后面，先跳过去读实参，再回来读函数体。
    this.pos = this.blockEnd(body);
    this.need('(');
    const args = this.list(')');
    names.forEach((name, index) => {
      this.scope[name] = args[index];
    });
    this.pos = body + 1;
    while (!this.eat('return')) this.assignment();
    this.eat(' ');
    return this.value();
  }

  /** 从 [start] 的左花括号找到配对的右花括号，返回它后面的位置。 */
  blockEnd(start) {
    let depth = 0;
    BRACE_OR_QUOTE.lastIndex = start;
    for (;;) {
      const match = BRACE_OR_QUOTE.exec(this.text);
      if (!match) return this.fail();
      if (match[0] === '"') {
        BRACE_OR_QUOTE.lastIndex = this.stringEnd(match.index);
      } else if (match[0] === '{') {
        depth++;
      } else if (--depth === 0) {
        return match.index + 1;
      }
    }
  }

  stringEnd(start) {
    let i = start + 1;
    for (;;) {
      i = this.text.indexOf('"', i);
      if (i < 0) this.fail();
      // 引号前面有奇数个反斜杠时是转义的引号。
      let back = i - 1;
      while (this.text[back] === '\\') back--;
      if ((i - 1 - back) % 2 === 0) return i + 1;
      i++;
    }
  }

  /** 在当前位置匹配 [pattern]（必须带 y 标志），匹配上就前进。 */
  take(pattern) {
    pattern.lastIndex = this.pos;
    const match = pattern.exec(this.text);
    if (!match) return '';
    this.pos = pattern.lastIndex;
    return match[0];
  }

  string() {
    // 大多数字符串没有转义，不用走 JSON.parse。
    const plain = this.take(PLAIN_STRING);
    if (plain) return plain.slice(1, -1);
    const end = this.stringEnd(this.pos);
    const raw = this.text.slice(this.pos, end);
    this.pos = end;
    try {
      return JSON.parse(raw);
    } catch (error) {
      return this.fail();
    }
  }

  word() {
    return this.take(WORD) || this.fail();
  }

  key() {
    return this.text[this.pos] === '"' ? this.string() : this.word();
  }

  /** `a[0]=1;`、`a.b=c;` */
  assignment() {
    let target = this.scope[this.word()];
    let name;
    for (;;) {
      if (this.eat('.')) {
        name = this.word();
      } else if (this.eat('[')) {
        name = this.key();
        this.need(']');
      } else {
        this.fail();
      }
      if (this.eat('=')) break;
      target = target && target[name];
    }
    if (!target || typeof target !== 'object' || name === '__proto__') this.fail();
    target[name] = this.value();
    this.need(';');
  }

  list(close) {
    const items = [];
    if (this.eat(close)) return items;
    for (;;) {
      items.push(this.value());
      if (this.eat(close)) return items;
      this.need(',');
    }
  }

  object() {
    const out = {};
    if (this.eat('}')) return out;
    for (;;) {
      const name = this.key();
      this.need(':');
      const value = this.value();
      if (name !== '__proto__') out[name] = value;
      if (this.eat('}')) return out;
      this.need(',');
    }
  }

  value() {
    if (this.text[this.pos] === '"') return this.string();
    if (this.eat('[')) return this.list(']');
    if (this.eat('{')) return this.object();
    if (this.eat('!0')) return true;
    if (this.eat('!1')) return false;
    if (this.eat('void 0')) return undefined;
    const number = this.take(NUMBER);
    if (number) return Number(number);
    const name = this.word();
    if (name === 'true') return true;
    if (name === 'false') return false;
    if (name === 'null') return null;
    if (name === 'undefined') return undefined;
    // `Array(3)`：先占位，后面的赋值语句再填。
    if (name === 'Array' && this.eat('(')) {
      this.list(')');
      return [];
    }
    if (!Object.prototype.hasOwnProperty.call(this.scope, name)) this.fail();
    return this.scope[name];
  }
}

// ─────────────── 内容源 ───────────────

function isPaid(item) {
  return item.locked === true || item.is_pay_comic === true || item.need_vip === true || item.is_vip_exclusive === true;
}

/** 「第12话 禁空神曲」取 12。 */
function chapterNumber(title) {
  const match = /^第?\s*(\d+(?:\.\d+)?)\s*[话話]/.exec(String(title || ''));
  return match ? Number(match[1]) : undefined;
}

/** 取第一份含 [key] 的数据，兼容 data[n].res.data 和 data[n] 两种位置。 */
function locate(root, key) {
  for (const item of (root && root.data) || []) {
    const inner = item && item.res && item.res.data;
    if (inner && inner[key]) return inner[key];
    if (item && item[key]) return item[key];
  }
  return undefined;
}

class Kuaikan extends Source {
  explore = [
    { title: '免费', load: (page) => this.filter({ pay_status: '1', sort: '1' }, page) },
    { title: '热门', load: (page) => this.filter({ sort: '2' }, page) },
    { title: '新上架', load: (page) => this.filter({ sort: '3' }, page) },
  ];

  category = {
    title: '快看漫画',
    parts: [
      { name: '题材', categories: TAGS.map((tag) => tag[1]), categoryParams: TAGS.map((tag) => tag[0]) },
    ],
  };

  categoryComics = {
    optionList: [
      { type: 'select', label: '排序', options: ['1-推荐', '2-热度', '3-新上架'], default: '1' },
      { type: 'select', label: '进度', options: ['0-全部', '1-连载中', '2-已完结'], default: '0' },
      { type: 'select', label: '收费', options: ['0-全部', '1-免费', '2-付费'], default: '0' },
    ],
    load: (category, param, options, page) => {
      const pick = (index, fallback) => (options && options[index]) || fallback;
      return this.filter({
        tag_id: param || (TAGS.find((tag) => tag[1] === category) || ['0'])[0],
        sort: pick(0, '1'),
        update_status: pick(1, '0'),
        pay_status: pick(2, '0'),
      }, page);
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const json = await this.json('/v1/search/topic?q=' + encodeURIComponent(text) +
        '&since=' + (page - 1) * PAGE_SIZE + '&size=' + PAGE_SIZE);
      const data = json.data || {};
      return this.toPage(data.hit, data.total);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const url = SITE + '/web/topic/' + encodeURIComponent(id) + '/';
      const topic = locate(await this.nuxt(url), 'topic_info');
      if (!topic || !topic.title) throw SourceError.parse('快看上找不到这部作品');
      const author = topic.user && topic.user.nickname;
      const tags = (topic.tags || []).filter((tag) => typeof tag === 'string');
      return new ComicDetails({
        id: String(id),
        title: topic.title,
        cover: topic.vertical_image_url || topic.cover_image_url || undefined,
        description: String(topic.description || '').trim() || undefined,
        authors: author ? [author] : [],
        tags: tags.length ? { 题材: tags } : {},
        url: url,
        chapters: (topic.comics || []).map((item) => new Chapter({
          id: String(item.id),
          title: (isPaid(item) ? '[付费] ' : '') + item.title,
          number: chapterNumber(item.title),
          // 付费章节只能去官网或官方 App 看。
          externalUrl: isPaid(item) ? SITE + '/web/comic/' + item.id + '/' : undefined,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const images = await this.images(chapterId);
      return images.urls.map((url, index) => new Page({
        index: index,
        url: url,
        extra: { fetchedAt: images.fetchedAt },
      }));
    },

    // 图片地址带签名，会过期：加载前检查，过期了重新取一次。
    resolvePage: async (comicId, chapterId, page) => {
      const fetchedAt = page.extra && page.extra.fetchedAt;
      if (fetchedAt && Date.now() - fetchedAt < IMAGE_TTL_MS) return page;
      const images = await this.images(chapterId);
      const url = images.urls[page.index];
      if (!url) throw SourceError.parse('这一话的图片数量变了，请重新打开');
      return new Page({ index: page.index, url: url, extra: { fetchedAt: images.fetchedAt } });
    },
  };

  // ─────────────── 内部方法 ───────────────

  async get(url) {
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('快看上没有这个页面');
    if (!res.ok) throw SourceError.network('快看返回了 ' + res.status);
    return res;
  }

  async json(path) {
    const res = await this.get(SITE + path);
    let json;
    try {
      json = res.json();
    } catch (error) {
      throw SourceError.parse('快看返回的不是 JSON');
    }
    if (json.code !== 200) throw new SourceError('快看：' + (json.message || '错误 ' + json.code));
    return json;
  }

  async nuxt(url) {
    return NuxtReader.read((await this.get(url)).text());
  }

  async filter(params, page) {
    const all = Object.assign({ tag_id: '0', update_status: '0', pay_status: '0', sort: '1' }, params);
    const query = Object.keys(all).map((key) => key + '=' + encodeURIComponent(all[key])).join('&');
    const json = await this.json('/search/mini/topic/multi_filter?page=' + page + '&size=' + PAGE_SIZE +
      '&label_dimension_origin=0&' + query);
    return this.toPage(json.hits && json.hits.topicMessageList, json.total);
  }

  toPage(list, total) {
    return {
      comics: (list || []).map((item) => new Comic({
        id: String(item.id || item.topic_id),
        title: String(item.title || '(无标题)').trim(),
        subtitle: item.author_name || (item.user && item.user.nickname) || undefined,
        cover: item.vertical_image_url || item.cover_image_url || undefined,
        tags: (item.category || []).filter((tag) => typeof tag === 'string'),
        description: item.latest_comic_title ? '更新至 ' + item.latest_comic_title : undefined,
      })),
      maxPage: Math.max(1, Math.ceil((Number(total) || 0) / PAGE_SIZE)),
    };
  }

  async images(chapterId) {
    const info = locate(await this.nuxt(SITE + '/web/comic/' + encodeURIComponent(chapterId) + '/'), 'comic_info');
    if (!info) throw SourceError.parse('这一话没有数据，站点结构可能已经变化');
    if (isPaid(info)) throw new SourceError('这一话要在快看付费后才能看');
    const urls = (info.comic_images || []).map((item) => item && item.url).filter((url) => !!url);
    if (!urls.length) throw new SourceError('这一话没有图片，可能要在快看登录或付费后才能看');
    return { urls: urls, fetchedAt: Date.now() };
  }
}

registerSource(Kuaikan);
