/*
 * Sunday Webry（サンデーうぇぶり）内容源（Hako 内置）
 *
 * 小学馆的官方日文漫画站，网页上公开的免费话不需要登录。
 * 页面都是服务端渲染的 HTML，数据从这几处拿：
 * - 连载一览：GET /series，每张卡片是 li.webry-series-item，链接指向第一话
 * - 搜索：网页的搜索结果是脚本渲染的，没有接口；这里用连载一览在本地过滤
 * - 详情：GET /episode/{id}，数据在 script#episode-json 的 data-value 里
 *   （HTML 实体编码的 JSON，readableProduct.series 给系列信息）
 * - 目录：GET /atom/series/{seriesId}，每条 entry 是一话（新到旧）
 * - 章节：网页上的图片做了打乱保护，应用里不加载图片，每话带 externalUrl，点开用浏览器到官网看
 */

const SITE = 'https://www.sunday-webry.com';
const LOCAL_PAGE_SIZE = 30;
const LIST_TTL_MS = 30 * 60 * 1000;

function decodeEntities(text) {
  let out = String(text === undefined || text === null ? '' : text);
  out = out.replace(/&#x([0-9a-fA-F]+);/g, (_, code) => String.fromCodePoint(parseInt(code, 16)));
  out = out.replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(parseInt(code, 10)));
  const named = [
    ['&nbsp;', ' '], ['&quot;', '"'], ['&apos;', "'"], ['&lt;', '<'], ['&gt;', '>'], ['&amp;', '&'],
  ];
  for (const pair of named) out = out.split(pair[0]).join(pair[1]);
  return out;
}

function toText(html) {
  return decodeEntities(String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, ' '));
}

function oneLine(html) {
  return toText(html).replace(/\s+/g, ' ').trim();
}

function normalize(text) {
  return String(text || '')
    .replace(/[\uff01-\uff5e]/g, (ch) => String.fromCharCode(ch.charCodeAt(0) - 0xfee0))
    .replace(/\s+/g, '')
    .toLowerCase();
}

function episodeIdOf(value) {
  const text = String(value === undefined || value === null ? '' : value);
  const match = /episode\/(\d+)/.exec(text) || /^(\d+)$/.exec(text);
  return match ? match[1] : '';
}

/** 连载一览的卡片。 */
function parseSeries(html) {
  const cards = [];
  const seen = {};
  const block = /<li[^>]*class="[^"]*webry-series-item[^"]*"[^>]*>([\s\S]{0,5000}?)<\/li>/g;
  let match;
  while ((match = block.exec(String(html || ''))) !== null) {
    const body = match[1];
    const link = /href="(https?:\/\/www\.sunday-webry\.com\/episode\/(\d+))"/.exec(body);
    if (!link) continue;
    const id = 'episode/' + link[2];
    if (seen[id]) continue;
    const title = oneLine((/class="[^"]*series-title[^"]*"[^>]*>([\s\S]*?)<\/h4>/.exec(body) || [])[1]);
    if (!title) continue;
    const cover = ((/data-src="([^"]+)"/.exec(body) || [])[1]) || '';
    const author = oneLine((/<p class="author">([\s\S]*?)<\/p>/.exec(body) || [])[1]);
    const description = oneLine((/<p class="series-short-description">([\s\S]*?)<\/p>/.exec(body) || [])[1]);
    seen[id] = true;
    cards.push(new Comic({
      id: id,
      title: title,
      subtitle: author || undefined,
      cover: cover.replace(/&amp;/g, '&') || undefined,
      description: description || undefined,
    }));
  }
  return cards;
}

/** 话页里 script#episode-json 的 data-value（先解实体再 JSON.parse）。 */
function parseProduct(html) {
  const text = String(html || '');
  const match = /<script[^>]*id=['"]episode-json['"][^>]*data-value=['"]([\s\S]*?)['"]\s*>/.exec(text);
  if (!match) return null;
  try {
    const data = JSON.parse(decodeEntities(match[1]));
    return data && data.readableProduct ? data.readableProduct : null;
  } catch (error) {
    return null;
  }
}

/** 系列目录：GET /atom/series/{id}，entry 新到旧排，返回时翻成正序。 */
function parseFeed(text) {
  const source = String(text || '');
  const description = oneLine((/<subtitle>([\s\S]*?)<\/subtitle>/.exec(source) || [])[1]);
  const chapters = [];
  const seen = {};
  const entry = /<entry>([\s\S]*?)<\/entry>/g;
  let match;
  while ((match = entry.exec(source)) !== null) {
    const body = match[1];
    const link = (/<link[^>]+href="([^"]+)"/.exec(body) || [])[1];
    const id = link ? episodeIdOf(link) : '';
    if (!id || seen[id]) continue;
    const title = oneLine((/<title>([\s\S]*?)<\/title>/.exec(body) || [])[1]) || ('第 ' + id + ' 话');
    const updated = (/<updated>([^<]+)<\/updated>/.exec(body) || [])[1];
    seen[id] = true;
    chapters.push(new Chapter({
      id: id,
      title: title,
      publishedAt: updated ? updated.trim() : undefined,
      externalUrl: SITE + '/episode/' + id,
    }));
  }
  chapters.reverse();
  return { chapters: chapters, description: description };
}

class SundayWebry extends Source {
  explore = [
    { title: '連載作品', load: (page) => this.list(page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = normalize(keyword);
      if (!text) return { comics: [], maxPage: 1 };
      const all = await this.cached('series', () => this.loadSeries());
      const hit = all.filter((comic) =>
        normalize(comic.title).indexOf(text) >= 0 ||
        normalize(comic.subtitle).indexOf(text) >= 0 ||
        normalize(comic.description).indexOf(text) >= 0);
      return this.slice(hit, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const episodeId = episodeIdOf(id);
      if (!episodeId) throw SourceError.parse('缺少作品 id');
      const html = await this.get('/episode/' + episodeId);
      const product = parseProduct(html);
      if (!product) throw SourceError.parse('Sunday Webry 上找不到这部作品');
      const series = product.series || {};
      const seriesId = String(series.id || '');
      if (!seriesId) throw SourceError.parse('这一话没有所属系列，可能已经下架');
      const feed = parseFeed(await this.get('/atom/series/' + encodeURIComponent(seriesId)));
      if (!feed.chapters.length) throw SourceError.parse('这部作品暂时没有网页公开的话');
      const cover = String(series.thumbnailUri || '');
      return new ComicDetails({
        id: 'episode/' + episodeId,
        title: oneLine(series.title),
        cover: cover || undefined,
        description: feed.description || undefined,
        url: SITE + '/episode/' + episodeId,
        chapters: feed.chapters,
      });
    },

    // 每话都带 externalUrl，应用会直接打开官网，不会走到这里。
    loadPages: async () => {
      throw new SourceError('Sunday Webry 的章节请到官网看');
    },
  };

  // ─────────────── 内部方法 ───────────────

  async get(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('Sunday Webry 上没有这个页面');
    if (!res.ok) throw SourceError.network('Sunday Webry 返回了 ' + res.status);
    return res.text();
  }

  async cached(key, load) {
    if (!this.lists) this.lists = {};
    const saved = this.lists[key];
    if (saved && Date.now() - saved.at < LIST_TTL_MS) return saved.list;
    const list = await load();
    this.lists[key] = { at: Date.now(), list: list };
    return list;
  }

  loadSeries() {
    return this.get('/series').then(parseSeries);
  }

  async list(page) {
    const all = await this.cached('series', () => this.loadSeries());
    return this.slice(all, page);
  }

  slice(all, page) {
    const start = (page - 1) * LOCAL_PAGE_SIZE;
    return {
      comics: all.slice(start, start + LOCAL_PAGE_SIZE),
      maxPage: Math.max(1, Math.ceil(all.length / LOCAL_PAGE_SIZE)),
    };
  }
}

registerSource(SundayWebry);
