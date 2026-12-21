/*
 * Comic Days（コミックDAYS）内容源（Hako 内置）
 *
 * 讲谈社的官方日文漫画站，网页上公开的免费话不需要登录。
 * 和 Sunday Webry、くらげバンチ共用同一套 gigaviewer 页面结构：
 * - 首页：GET /，书卡片链接直接指向 /episode/{id} 或 /series/{id}/first_episode
 * - 搜索：GET /search?q={keyword}，服务端渲染的结果列表
 * - 详情：GET /episode/{id}（或 /series/{id}/first_episode），
 *   script#episode-json 的 data-value 是 HTML 实体编码的 JSON：
 *   readableProduct.series 给系列信息
 * - 目录：GET /atom/series/{seriesId}，每条 entry 是一话（新到旧）
 * - 章节：网页上的图片做了打乱保护，应用里不加载图片，每话带 externalUrl，点开用浏览器到官网看
 */

const SITE = 'https://comic-days.com';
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
  const text = String(value === undefined || value === null ? '' : value);
  const match = /episode\/(\d+)/.exec(text) || /^(\d+)$/.exec(text);
  return match ? match[1] : '';
}

/** 首页的卡片：<a href=".../episode/{id}"> 或 <a href=".../series/{id}/first_episode"> 里包着 img。 */
function parseHome(html) {
  const cards = [];
  const seen = {};
  const pattern = /<a href="(https?:\/\/comic-days\.com\/(?:episode\/\d+|series\/\d+\/first_episode))"[^>]*>\s*<img[^>]*>/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const href = match[1];
    const id = href.replace(SITE + '/', '');
    if (seen[id]) continue;
    const anchor = match[0];
    const image = ((/src="([^"]+)"/.exec(anchor) || [])[1]) || ((/data-src="([^"]+)"/.exec(anchor) || [])[1]) || '';
    const alt = oneLine((/alt="([^"]*)"/.exec(anchor) || [])[1]);
    if (!image && !alt) continue;
    seen[id] = true;
    cards.push(new Comic({
      id: id,
      title: alt || (' BOOk ' + id),
      cover: image || undefined,
    }));
  }
  return cards;
}

/** 搜索结果：每个 li 里有 p.series-title，指向 /episode/{id}。 */
function parseSearch(html) {
  const source = String(html || '');
  const cards = [];
  const seen = {};
  const chunks = source.split(/<li\b/i);
  for (let index = 1; index < chunks.length; index++) {
    const chunk = chunks[index];
    if (chunk.indexOf('series-title') < 0) continue;
    const link = /href="(https?:\/\/comic-days\.com\/episode\/(\d+)|https?:\/\/comic-days\.com\/series\/\d+\/first_episode)"/.exec(chunk);
    if (!link) continue;
    const id = link[1].replace(SITE + '/', '');
    if (seen[id]) continue;
    const title = oneLine((/<p class="series-title"[^>]*>([\s\S]*?)<\/p>/.exec(chunk) || [])[1]);
    if (!title) continue;
    const cover = ((/<img[^>]*src="([^"]+)"/.exec(chunk) || [])[1]) || '';
    seen[id] = true;
    cards.push(new Comic({
      id: id,
      title: title,
      cover: cover || undefined,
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

class ComicDays extends Source {
  explore = [
    { title: '推荐', load: (page) => this.home(page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const html = await this.get('/search?q=' + encodeURIComponent(text));
      return { comics: parseSearch(html), maxPage: 1 };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const key = String(id || '').replace(/^\/+/, '');
      if (!key) throw SourceError.parse('缺少作品 id');
      const product = parseProduct(await this.get('/' + key));
      if (!product) throw SourceError.parse('Comic Days 上找不到这部作品');
      const series = product.series || {};
      const seriesId = String(series.id || '');
      if (!seriesId) throw SourceError.parse('这一话没有所属系列，可能已经下架');
      const feed = parseFeed(await this.get('/atom/series/' + encodeURIComponent(seriesId)));
      if (!feed.chapters.length) throw SourceError.parse('这部作品暂时没有网页公开的话');
      const cover = String(series.thumbnailUri || '');
      return new ComicDetails({
        id: key,
        title: oneLine(series.title),
        cover: cover || undefined,
        description: feed.description || undefined,
        url: SITE + '/' + key,
        chapters: feed.chapters,
      });
    },

    // 每话都带 externalUrl，应用会直接打开官网，不会走到这里。
    loadPages: async () => {
      throw new SourceError('Comic Days 的章节请到官网看');
    },
  };

  // ─────────────── 内部方法 ───────────────

  async get(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('Comic Days 上没有这个页面');
    if (!res.ok) throw SourceError.network('Comic Days 返回了 ' + res.status);
    return res.text();
  }

  async home(page) {
    if (page > 1) return { comics: [], maxPage: 1 };
    const html = await this.get('/');
    const cards = parseHome(html);
    const seen = {};
    const unique = [];
    for (const card of cards) {
      if (seen[card.id]) continue;
      seen[card.id] = true;
      unique.push(card);
    }
    return { comics: unique.slice(0, LOCAL_PAGE_SIZE), maxPage: 1 };
  }
}

registerSource(ComicDays);
