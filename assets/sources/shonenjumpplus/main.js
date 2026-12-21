/*
 * 少年ジャンプ＋ 内容源（Hako 内置）
 *
 * 参考 Venera 社区配置包里的 shonen_jump_plus 源重写：
 * - 首页 / 连载列表 / 搜索：服务端 HTML，卡片是 li.series-list-item 等，Series id 从 data-series-id
 *   或封面地址（series-thumbnail/{id}-…）里取
 * - 目录：/api/viewer/readable_product_pagination_information + pagination_readable_products（或 custom_tabs）
 * - 详情：/episode/{id} 的 script#episode-json 的 data-value（JSON，里面是 readableProduct）
 * - 章节：网页上的图片做了打乱保护，应用里不加载图片，每话带 externalUrl，点开用浏览器到官网看
 */

const SITE = 'https://shonenjumpplus.com';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';
const LOCAL_PAGE_SIZE = 30;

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

function episodeIdOf(value) {
  const match = /episode\/(\d+)/.exec(String(value || ''));
  if (match) return match[1];
  return /^\d{12,25}$/.test(String(value || '')) ? String(value) : '';
}

function seriesIdOf(value) {
  return /^\d{12,25}$/.test(String(value || '')) ? String(value) : '';
}

function decodeURIComponentSafe(text) {
  try { return decodeURIComponent(text); } catch (error) { return text; }
}

/** 从卡片 `<li>` 里解析；没有 seriesId 的跳过。 */
function parseCard(attrs, body) {
  const link = /href="(https?:\/\/shonenjumpplus\.com\/episode\/(\d+))"[^>]*/.exec(body) || /href="(\/episode\/(\d+))"/.exec(body);
  if (!link) return null;
  const img = /<img[^>]*>/g.exec(body);
  if (!img) return null;
  const imgTag = img[0];
  const cover = (/data-src="([^"]+)"/.exec(imgTag) || [])[1] || (/src="([^"]+)"/.exec(imgTag) || [])[1] || '';
  if (!cover || /spacer\.png/.test(cover)) return null;

  let seriesId = (/data-series-id="(\d{12,25})"/.exec(attrs) || [])[1] || '';
  if (!seriesId) {
    const decoded = decodeURIComponentSafe(cover);
    const match = /\/series-(?:sub-thumbnail[^/]*|thumbnail)\/(\d+)-/.exec(decoded);
    if (match) seriesId = match[1];
  }
  if (!/^\d{12,25}$/.test(seriesId)) return null;

  let title = (/data-title="([^"]+)"/.exec(attrs) || [])[1] || '';
  if (!title) {
    title = oneLine(((/<p[^>]*class="[^"]*series-title[^"]*"[^>]*>([\s\S]*?)<\/p>/.exec(body) || [])[1]) ||
      ((/<h[234][^>]*class="[^"]*(?:series-title|daily-series-title)[^"]*"[^>]*>([\s\S]*?)<\/h[234]>/.exec(body) || [])[1]) ||
      ((/alt="([^"]+)"/.exec(imgTag) || [])[1]) || '');
  }
  title = oneLine(title);
  if (!title) return null;
  const author = oneLine((/<p[^>]*class="[^"]*(?:author|series-list-author|daily-series-author)[^"]*"[^>]*>([\s\S]*?)<\/p>/.exec(body) || [])[1]);
  return { id: 'web:' + seriesId, title: title, cover: cover, subtitle: author || undefined };
}

/** 扫一遍 HTML 里所有 li 卡片。 */
function parseCards(html) {
  const text = String(html || '');
  const cards = [];
  const seen = {};
  const blockPattern = /<li\b([^>]*)>([\s\S]{0,4000}?)<\/li>/g;
  let block;
  while ((block = blockPattern.exec(text)) !== null) {
    const attrs = block[1] || '';
    const body = block[2] || '';
    if (body.indexOf('/episode/') < 0) continue;
    if (attrs.indexOf('data-title=') < 0 && body.indexOf('series-title') < 0 && body.indexOf('daily-series-title') < 0) continue;
    const card = parseCard(attrs, body);
    if (!card || seen[card.id]) continue;
    seen[card.id] = true;
    cards.push(new Comic({
      id: card.id,
      title: card.title,
      cover: card.cover,
      subtitle: card.subtitle,
      url: SITE + '/episode/' + episodeIdOf((/episode\/(\d+)/.exec(body) || [])[0] || ''),
    }));
  }
  return cards;
}

function pageFromHtml(html) {
  const cards = parseCards(html);
  return { comics: cards, maxPage: 1 };
}

/** 话页的 episode-json（HTML 实体编码的 JSON，readableProduct 在顶层）。 */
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

class ShonenJumpPlus extends Source {
  explore = [
    { title: '更新', load: (page) => this.home(page) },
    { title: '連載作品', load: (page) => this.seriesList(page, '') },
    { title: '短篇作品', load: (page) => this.seriesList(page, 'oneshot') },
    { title: '完結作品', load: (page) => this.seriesList(page, 'finished') },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const number = Math.max(1, parseInt(page || 1, 10));
      const html = await this.get('/search?q=' + encodeURIComponent(text) + (number > 1 ? '&page=' + number : ''));
      const result = pageFromHtml(html);
      let maxPage = number;
      const pagerPattern = /href="[^"]*[?&]page=(\d+)/g;
      let m;
      while ((m = pagerPattern.exec(html)) !== null) {
        const value = parseInt(m[1], 10);
        if (isFinite(value) && value > maxPage) maxPage = value;
      }
      return { comics: result.comics, maxPage: maxPage };
    },
  };

  comic = {
    loadInfo: async (id) => {
      let seriesId = String(id || '').replace(/^web:/, '');
      if (!/^\d{12,25}$/.test(seriesId)) throw SourceError.parse('缺少作品 id');
      const entries = await this.catalog(seriesId);
      if (!entries.length) throw SourceError.parse('这部作品暂时没有可读的章节');
      const firstId = entries[0].id;
      const html = await this.get('/episode/' + firstId);
      const product = parseProduct(html);
      if (!product) throw SourceError.parse('少年ジャンプ＋ 未返回章节数据，可能需要登录或网页已变化');
      const series = (product && product.series) || {};
      if (String(series.id) !== seriesId) throw SourceError.parse('少年ジャンプ＋ 作品目录与详情不匹配');
      const title = oneLine((/<[^>]*class="[^"]*series-header-title[^"]*"[^>]*>([\s\S]*?)<\//.exec(html) || [])[1]) || oneLine(series.title);
      const author = oneLine((/<[^>]*class="[^"]*series-header-author[^"]*"[^>]*>([\s\S]*?)<\//.exec(html) || [])[1]) ||
        ((/<[^>]*class="[^"]*series-header-author[^"]*"[^>]*>([\s\S]*?)<\//.exec(html) || [])[1]) || '';
      const description = oneLine((/<[^>]*class="[^"]*series-header-description[^"]*"[^>]*>([\s\S]*?)<\//.exec(html) || [])[1]);
      const cover = series.thumbnailUri ||
        ((/<img[^>]*class="[^"]*series-header-image[^"]*"[^>]*src="([^"]+)"/.exec(html) || [])[1]) || '';
      if (!title) throw SourceError.parse('少年ジャンプ＋ 作品标题缺失');
      return new ComicDetails({
        id: 'web:' + seriesId,
        title: title,
        subtitle: author || undefined,
        cover: cover || undefined,
        description: description || undefined,
        url: SITE + '/episode/' + firstId,
        chapters: entries.map((entry) => new Chapter({
          id: entry.id,
          title: entry.title,
          externalUrl: SITE + '/episode/' + entry.id,
        })),
      });
    },

    // 每话都带 externalUrl，应用会直接打开官网，不会走到这里。
    loadPages: async () => {
      throw new SourceError('少年ジャンプ＋ 的章节请到官网看');
    },
  };

  // ─────────────── 内部方法 ───────────────

  async get(path, json) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const headers = {
      'User-Agent': UA,
      Referer: SITE + '/',
      'Accept-Language': 'ja,en;q=0.7',
    };
    if (json) headers.Accept = 'application/json';
    const res = await Network.get(url, headers);
    if (res.status === 404) throw SourceError.parse('少年ジャンプ＋ 上没有这个页面');
    if (!res.ok) throw SourceError.network('少年ジャンプ＋ 返回了 ' + res.status);
    return json ? JSON.parse(res.text()) : res.text();
  }

  async home(page) {
    if (page > 1) return { comics: [], maxPage: 1 };
    return pageFromHtml(await this.get('/'));
  }

  async seriesList(page, kind) {
    const number = Math.max(1, parseInt(page || 1, 10));
    const html = await this.get('/series' + (kind ? '/' + kind : ''));
    const all = parseCards(html);
    const start = (number - 1) * LOCAL_PAGE_SIZE;
    return {
      comics: all.slice(start, start + LOCAL_PAGE_SIZE),
      maxPage: Math.max(1, Math.ceil(all.length / LOCAL_PAGE_SIZE)),
    };
  }

  async catalog(seriesId) {
    const query = 'type=episode&aggregate_id=' + encodeURIComponent(seriesId);
    const info = await this.get('/api/viewer/readable_product_pagination_information?' + query, true);
    const total = Number(info && info.readable_products_count);
    const perPage = Number((info && info.per_page) || 50);
    if (!isFinite(total) || total < 1 || total > 20000) throw SourceError.parse('少年ジャンプ＋ 目录分页数据无效');
    if (!isFinite(perPage) || perPage < 1 || perPage > 200) throw SourceError.parse('少年ジャンプ＋ 目录分页大小无效');
    const result = [];
    const seen = {};
    const add = (items) => {
      if (!Array.isArray(items) || !items.length) return false;
      for (const item of items) {
        const id = episodeIdOf(item.readable_product_id || item.viewer_uri);
        if (!id || !item.title || seen[id]) continue;
        seen[id] = true;
        const locked = item.purchase_info && item.purchase_info.can_read === false;
        result.push({ id: id, title: oneLine(item.title) + (locked ? '【官网需权限】' : '') });
      }
      return true;
    };
    if (!info.type || info.type === 'number') {
      const pageCount = Math.ceil(total / perPage);
      if (pageCount > 200) throw SourceError.parse('少年ジャンプ＋ 目录页数过多，请在官网查看');
      for (let offset = 0; offset < total; offset += perPage) {
        const items = await this.get('/api/viewer/pagination_readable_products?' + query + '&offset=' + offset + '&limit=' + perPage + '&sort_order=asc&is_guest=1', true);
        if (!add(items)) throw SourceError.parse('少年ジャンプ＋ 目录分页为空，请刷新重试');
        if (items.length !== Math.min(perPage, total - offset)) throw SourceError.parse('少年ジャンプ＋ 目录分页不完整，请刷新重试');
      }
    } else if (info.type === 'custom_tabs' && Array.isArray(info.tabs) && info.tabs.length <= 200) {
      for (const tab of info.tabs) {
        if (tab && tab.key === undefined) throw SourceError.parse('少年ジャンプ＋ 目录分组缺少标识');
        const items = await this.get('/api/viewer/pagination_readable_products_custom_tabs?' + query + '&custom_tab_key=' + encodeURIComponent(tab && tab.key) + '&sort_order=asc&is_guest=1', true);
        if (!add(items)) throw SourceError.parse('少年ジャンプ＋ 目录分页为空，请刷新重试');
      }
    } else {
      throw SourceError.parse('少年ジャンプ＋ 目录类型已变化，请更新漫画源');
    }
    if (result.length !== total) throw SourceError.parse('少年ジャンプ＋ 目录未完整取得（' + result.length + '/' + total + '），请刷新重试');
    return result;
  }
}

registerSource(ShonenJumpPlus);
