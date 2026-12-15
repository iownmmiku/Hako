/*
 * Flame Comics 内容源（Hako 内置）
 *
 * 英文漫画站，主打韩漫 / 网漫的官方英文版，免费阅读不用登录，国内可直连。
 * 站点是 Next.js 静态站，没有搜索接口，能用的三个口子：
 * - 作品表：GET /api/series（JSON，全部作品 + 状态 + 封面文件名）
 * - 详情：GET /series/{id}，页面里的 JSON-LD 带完整目录（hasPart）
 * - 图片：GET /series/{id}/{chapterId}，正文图都在 cdn.flamecomics.xyz 的
 *   /uploads/images/series/{id}/{chapterId}/ 目录下
 */

const SITE = 'https://flamecomics.xyz';
const CDN = 'https://cdn.flamecomics.xyz';
const PAGE_SIZE = 24;
// 作品表一次给全站，这里缓存一份，搜索和分页都在这份上做。
const CACHE_TTL_MS = 10 * 60 * 1000;

const ENTITIES = [
  ['&nbsp;', ' '], ['&amp;', '&'], ['&quot;', '"'], ['&#39;', "'"],
  ['&lt;', '<'], ['&gt;', '>'], ['&#039;', "'"], ['&hellip;', '…'],
];

function decodeEntities(text) {
  let out = String(text === undefined || text === null ? '' : text);
  for (const pair of ENTITIES) out = out.split(pair[0]).join(pair[1]);
  return out;
}

function toText(html) {
  return decodeEntities(String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, ' '));
}

function oneLine(html) {
  return toText(html).replace(/\s+/g, ' ').trim();
}

function group(pattern, text) {
  const match = pattern.exec(String(text || ''));
  return match && match[1] !== undefined ? match[1] : '';
}

function statusOf(text) {
  const value = String(text || '').toLowerCase();
  if (value.indexOf('ongoing') >= 0) return 'ongoing';
  if (value.indexOf('completed') >= 0) return 'completed';
  if (value.indexOf('hiatus') >= 0) return 'hiatus';
  if (value.indexOf('dropped') >= 0) return 'cancelled';
  return undefined;
}

class FlameComics extends Source {
  explore = [
    { title: '全部作品', load: (page) => this.list('', page) },
    { title: '连载中', load: (page) => this.list('ongoing', page) },
    { title: '已完结', load: (page) => this.list('completed', page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim().toLowerCase();
      if (!text) return { comics: [], maxPage: 1 };
      const all = await this.seriesIndex();
      const matched = all.filter((item) => String(item.label || '').toLowerCase().indexOf(text) >= 0);
      return this.slice(matched, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const text = await this.page('/series/' + encodeURIComponent(id));
      const detail = this.parseDetail(text, id);
      const chapters = detail.chapters;
      if (chapters.length === 0) throw SourceError.parse('这部作品没有可读的章节');
      const tags = {};
      if (detail.tags.length) tags['类型'] = detail.tags;
      return new ComicDetails({
        title: detail.title || ('Flame #' + id),
        altTitles: detail.altTitles,
        cover: detail.cover,
        description: detail.description,
        authors: detail.authors,
        tags: tags,
        status: detail.status,
        url: SITE + '/series/' + id,
        chapters: chapters.map((item) => new Chapter({
          id: item.id,
          title: item.title,
          number: item.number,
          publishedAt: item.publishedAt,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const text = await this.page('/series/' + encodeURIComponent(comicId) + '/' + encodeURIComponent(chapterId));
      const urls = this.images(text, comicId, chapterId);
      if (urls.length === 0) throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('Flame Comics 上没有这个页面');
    if (!res.ok) throw SourceError.network('Flame Comics 返回了 ' + res.status);
    return res.text();
  }

  /** 作品表：/api/series 的 JSON，带 10 分钟缓存。 */
  async seriesIndex() {
    const now = Date.now();
    if (this.cache && now - this.cache.at < CACHE_TTL_MS) return this.cache.list;
    const res = await Network.get(SITE + '/api/series', { referer: SITE + '/' });
    if (!res.ok) throw SourceError.network('Flame Comics 返回了 ' + res.status);
    let list;
    try {
      list = res.json();
    } catch (error) {
      throw SourceError.parse('Flame Comics 的作品表不是 JSON');
    }
    if (!Array.isArray(list)) throw SourceError.parse('Flame Comics 的作品表格式不对');
    this.cache = { at: now, list: list };
    return list;
  }

  /**
   * 详情页解析。作品页把完整数据放在 `__NEXT_DATA__` 里（series + 全部 chapters），
   * 拿不到时退回页面里的 JSON-LD（只有最新 10 话）。
   */
  parseDetail(text, id) {
    const result = {
      title: '',
      altTitles: [],
      cover: undefined,
      description: undefined,
      authors: [],
      tags: [],
      status: undefined,
      chapters: [],
    };
    const nextData = /<script id="__NEXT_DATA__"[^>]*>([\s\S]*?)<\/script>/.exec(String(text || ''));
    let pageProps = null;
    if (nextData) {
      try {
        const payload = JSON.parse(nextData[1]);
        pageProps = payload && payload.props && payload.props.pageProps ? payload.props.pageProps : null;
      } catch (error) {
        pageProps = null;
      }
    }
    if (pageProps) {
      const series = pageProps.series || {};
      result.title = oneLine(series.title);
      result.altTitles = Array.isArray(series.altTitles)
        ? series.altTitles.map((name) => oneLine(name)).filter((name) => !!name && name !== result.title)
        : [];
      result.cover = this.coverUrl(series.cover, id);
      result.description = series.description ? oneLine(series.description) : undefined;
      const authors = [];
      if (series.author) authors.push(oneLine(series.author));
      if (series.artist && oneLine(series.artist) !== authors[0]) authors.push(oneLine(series.artist));
      result.authors = authors.filter((name) => !!name);
      result.tags = Array.isArray(series.tags) ? series.tags.map((tag) => oneLine(tag)).filter((tag) => !!tag) : [];
      result.status = statusOf(series.status);
      const chapters = Array.isArray(pageProps.chapters) ? pageProps.chapters : [];
      for (const item of chapters) {
        if (!item || !item.token) continue;
        const number = Number(item.chapter);
        result.chapters.push({
          id: String(item.token),
          title: oneLine(item.title) || ('Chapter ' + (item.chapter || '')),
          number: isFinite(number) ? number : undefined,
          publishedAt: typeof item.release_date === 'number' ? item.release_date * 1000 : undefined,
        });
      }
    }
    if (result.chapters.length === 0) this.fillFromStructuredData(text, result);
    result.chapters.sort((a, b) => {
      const left = a.number === undefined ? -1 : a.number;
      const right = b.number === undefined ? -1 : b.number;
      return left - right;
    });
    if (!result.title) result.title = oneLine(group(/<title[^>]*>([^<]+)<\/title>/, text));
    if (!result.cover) {
      const og = group(/<meta property="og:image" content="([^"]+)"/, text);
      result.cover = og ? og.replace(/\?.*$/, '') : undefined;
    }
    if (!result.description) result.description = oneLine(group(/<meta name="description" content="([^"]+)"/, text)) || undefined;
    if (!result.status) result.status = statusOf(oneLine(group(/(Ongoing|Completed|Hiatus|Dropped)/, text)));
    return result;
  }

  /** 封面字段可能只是文件名，也可能带目录，统一拼成 CDN 地址。 */
  coverUrl(cover, id) {
    if (!cover) return undefined;
    const text = String(cover).trim();
    if (!text) return undefined;
    if (/^https?:\/\//i.test(text)) return text.replace(/\?.*$/, '');
    if (text.charAt(0) === '/') return CDN + text.replace(/\?.*$/, '');
    if (text.indexOf('uploads/') >= 0) return CDN + '/' + text.replace(/^\/+/, '').replace(/\?.*$/, '');
    return CDN + '/uploads/images/series/' + id + '/' + text.replace(/^\/+/, '').replace(/\?.*$/, '');
  }

  /** 详情页里的 JSON-LD（漫画条目那条，带 hasPart 目录）。 */
  fillFromStructuredData(text, result) {
    const pattern = /<script[^>]+type="application\/ld\+json"[^>]*>([\s\S]*?)<\/script>/g;
    let match;
    while ((match = pattern.exec(String(text || ''))) !== null) {
      let data;
      try {
        data = JSON.parse(match[1]);
      } catch (error) {
        continue;
      }
      const list = Array.isArray(data) ? data : [data];
      for (const item of list) {
        if (!item || !item.hasPart) continue;
        if (!result.title) result.title = oneLine(item.name);
        if (!result.description && item.description) result.description = oneLine(item.description);
        if (Array.isArray(item.genre)) result.tags = item.genre.map((tag) => oneLine(tag)).filter((tag) => !!tag);
        if (!result.authors.length && item.author && item.author.name) result.authors = [oneLine(item.author.name)];
        if (!result.status) result.status = statusOf(item.status);
        for (const part of item.hasPart) {
          if (!part || !part.identifier) continue;
          result.chapters.push({
            id: String(part.identifier),
            title: oneLine(part.name) || 'Chapter ' + (part.position || ''),
            number: typeof part.position === 'number' ? part.position : undefined,
            publishedAt: part.datePublished ? Date.parse(part.datePublished) : undefined,
          });
        }
        return;
      }
    }
  }

  /** 正文图都在 /uploads/images/series/{id}/{chapterId}/ 下，别把封面和图标的地址算进来。 */
  images(text, comicId, chapterId) {
    const urls = [];
    const seen = {};
    const folder = '/uploads/images/series/' + comicId + '/' + chapterId + '/';
    const pattern = /https?:\/\/cdn\.flamecomics\.xyz\/[^"'\s)<>]+?\.(?:webp|jpg|jpeg|png)(?:\?[^"'\s)<>]*)?/g;
    let match;
    while ((match = pattern.exec(String(text || ''))) !== null) {
      const url = decodeEntities(match[0]);
      if (url.indexOf(folder) < 0) continue;
      if (seen[url]) continue;
      seen[url] = true;
      urls.push(url);
    }
    return urls;
  }

  async list(status, page) {
    const all = await this.seriesIndex();
    const filtered = status
      ? all.filter((item) => statusOf(item.status) === status)
      : all;
    return this.slice(filtered, page);
  }

  slice(items, page) {
    const start = (page - 1) * PAGE_SIZE;
    const rows = items.slice(start, start + PAGE_SIZE);
    return {
      comics: rows.map((item) => this.toComic(item)),
      maxPage: Math.max(1, Math.ceil(items.length / PAGE_SIZE)),
    };
  }

  toComic(item) {
    const id = String(item.id);
    const image = item.image ? CDN + '/uploads/images/series/' + id + '/' + String(item.image).replace(/^\/+/, '') : '';
    return new Comic({
      id: id,
      title: oneLine(item.label) || ('Flame #' + id),
      cover: image || undefined,
      status: statusOf(item.status),
      description: item.chapter_count ? item.chapter_count + ' 话' : undefined,
      url: SITE + '/series/' + id,
    });
  }
}

registerSource(FlameComics);
