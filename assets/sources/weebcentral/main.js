/*
 * WeebCentral 内容源（Hako 内置）
 *
 * MangaSee 的接任站，英文漫画全库，免费章节不用登录，国内可以直连。
 * 站点是服务端渲染的 HTML，接口思路照 Mihon 的 WeebCentral 扩展：
 * - 列表 / 搜索：GET /search/data?text=&limit=&offset=&sort=&order=（返回一段 HTML）
 * - 详情：GET /series/{id}/{slug}
 * - 目录：GET /series/{id}/{slug}/full-chapter-list
 * - 图片：GET /chapters/{chapterId}/images?is_prev=False&current_page=1&reading_style=long_strip
 */

const SITE = 'https://weebcentral.com';
const PAGE_SIZE = 32;
// 目录页一次给全部章节，超长的作品会很大，这里留个上限防止异常页面把内存吃满。
const MAX_CHAPTERS = 5000;
// 图片接口一般一次给全，个别超长话可能分页，最多翻这么多页。
const MAX_IMAGE_PAGES = 8;

const SORTS = [
  { id: 'popular', title: '人气', sort: 'Popularity', order: 'Descending' },
  { id: 'latest', title: '最近更新', sort: 'Latest Updates', order: 'Descending' },
];

// ─────────────── 文本小工具 ───────────────

const ENTITIES = [
  ['&nbsp;', ' '], ['&amp;', '&'], ['&quot;', '"'], ['&#39;', "'"],
  ['&lt;', '<'], ['&gt;', '>'], ['&#039;', "'"],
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

/** 81300 → "81.3 GB" 这样的字不用，这里只要标题和地址。 */
function absolute(href) {
  const link = String(href || '').trim();
  if (!link) return '';
  if (/^https?:\/\//i.test(link)) return link;
  if (link.indexOf('//') === 0) return 'https:' + link;
  return SITE + (link.charAt(0) === '/' ? link : '/' + link);
}

function group(pattern, text) {
  const match = pattern.exec(String(text || ''));
  return match && match[1] !== undefined ? match[1] : '';
}

// ─────────────── 页面解析 ───────────────

/** 列表项：`<article class="bg-base-300 …">` 里一个 /series/{id}/{slug} 链接，封面在 picture 里。 */
function parseItems(html) {
  const comics = [];
  const seen = {};
  for (const chunk of String(html || '').split('<article class="bg-base-300')) {
    const link = /href="(?:https:\/\/weebcentral\.com)?\/series\/([A-Z0-9]+)\/([^"?#]+)"/.exec(chunk);
    if (!link) continue;
    const id = link[1] + '/' + link[2];
    if (seen[id]) continue;
    seen[id] = true;
    const title = oneLine(group(/alt="([^"]+) cover"/, chunk)) || link[2].replace(/-/g, ' ');
    const cover = group(/<source srcset="([^"\s]+)"/, chunk) || group(/<img[^>]+src="([^"]+)"/, chunk);
    comics.push(new Comic({
      id: id,
      title: title,
      cover: cover ? absolute(cover) : undefined,
      url: SITE + '/series/' + id,
    }));
  }
  return comics;
}

/** 详情页的标题、封面、作者、题材、状态和简介。 */
function parseInfo(html) {
  const text = String(html || '');
  const title = oneLine(group(/<title>([^|]+)\|/, text)) || oneLine(group(/<h1[^>]*>([\s\S]*?)<\/h1>/, text));
  const cover = absolute(group(/<meta property="og:image" content="([^"]+)"/, text));
  const description = oneLine(group(/<meta name="description" content="([^"]+)"/, text));
  const authors = [];
  const authorBlock = group(/Author\(s\)[\s\S]{0,60}?<\/strong>([\s\S]{0,400}?)<\/li>/, text);
  const authorPattern = /<a[^>]*>([^<]+)<\/a>/g;
  let match;
  while ((match = authorPattern.exec(authorBlock)) !== null) {
    const name = oneLine(match[1]);
    if (name) authors.push(name);
  }
  const tags = [];
  const tagBlock = group(/Tags?\(s\)[\s\S]{0,60}?<\/strong>([\s\S]{0,900}?)<\/li>/, text);
  const tagPattern = /<a[^>]*>([^<]+)<\/a>/g;
  while ((match = tagPattern.exec(tagBlock)) !== null) {
    const name = oneLine(match[1]);
    if (name) tags.push(name);
  }
  const statusText = oneLine(group(/Status:[\s\S]{0,60}?<\/strong>([\s\S]{0,200}?)<\/li>/, text)).toLowerCase();
  const status = statusText.indexOf('ongoing') >= 0
    ? 'ongoing'
    : statusText.indexOf('complete') >= 0
      ? 'completed'
      : statusText.indexOf('hiatus') >= 0
        ? 'hiatus'
        : statusText.indexOf('cancel') >= 0
          ? 'cancelled'
          : undefined;
  return { title: title, cover: cover, description: description, authors: authors, tags: tags, status: status };
}

/** 目录：每话是一个 `<a href="/chapters/{uuid}">`，标题在同一条里的 `<span class="">` 里。 */
function parseChapters(html) {
  const chapters = [];
  const seen = {};
  // 锚点里的 x-show 属性很长，标题要往后找远一点；标题一定带 Chapter。
  const pattern = /<a href="\/chapters\/([A-Z0-9]+)"[\s\S]{0,1500}?<span class="">([^<]*Chapter[^<]*)<\/span>/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const id = match[1];
    if (seen[id]) continue;
    const title = oneLine(match[2]) || 'Chapter ' + (chapters.length + 1);
    const number = /Chapter\s*([\d.]+)/i.exec(title);
    seen[id] = true;
    chapters.push({ id: id, title: title, number: number ? Number(number[1]) : undefined });
    if (chapters.length >= MAX_CHAPTERS) break;
  }
  // 目录是从新到旧给的，阅读器要旧的在前。
  chapters.sort((a, b) => {
    const left = a.number === undefined ? Number.MAX_SAFE_INTEGER : a.number;
    const right = b.number === undefined ? Number.MAX_SAFE_INTEGER : b.number;
    return left - right;
  });
  return chapters;
}

/** 图片页：`<img src="…">`，跳过站点自己的静态资源。 */
function parseImages(html) {
  const urls = [];
  const seen = {};
  const pattern = /<img[^>]+src="([^"]+)"/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const url = decodeEntities(match[1]).trim();
    if (!/^https?:\/\//i.test(url)) continue;
    if (url.indexOf('/static/') >= 0) continue;
    if (seen[url]) continue;
    seen[url] = true;
    urls.push(url);
  }
  return urls;
}

class WeebCentral extends Source {
  explore = SORTS.map((sort) => ({
    title: sort.title,
    load: (page) => this.list(sort, page),
  }));

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const html = await this.page('/search/data?text=' + encodeURIComponent(text) +
        '&limit=' + PAGE_SIZE + '&offset=' + this.offset(page) + '&sort=Best%20Match&order=Descending');
      return { comics: parseItems(html) };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const path = this.seriesPath(id);
      const html = await this.page(path);
      const info = parseInfo(html);
      if (!info.title) throw SourceError.parse('WeebCentral 上找不到这部作品');
      // 目录接口只认作品 id，带上别名反而会 404。
      const chapters = parseChapters(await this.page(this.chapterListPath(id)));
      if (chapters.length === 0) throw SourceError.parse('这部作品没有可读的章节');
      const tags = {};
      if (info.tags.length) tags['类型'] = info.tags;
      return new ComicDetails({
        title: info.title,
        cover: info.cover || undefined,
        description: info.description || undefined,
        authors: info.authors,
        tags: tags,
        status: info.status,
        url: SITE + path,
        chapters: chapters.map((item) => new Chapter({
          id: item.id,
          title: item.title,
          number: item.number,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const urls = [];
      for (let page = 1; page <= MAX_IMAGE_PAGES; page++) {
        const html = await this.page('/chapters/' + encodeURIComponent(chapterId) +
          '/images?is_prev=False&current_page=' + page + '&reading_style=long_strip');
        const images = parseImages(html);
        if (images.length === 0) break;
        let added = 0;
        for (const url of images) {
          if (urls.indexOf(url) >= 0) continue;
          urls.push(url);
          added++;
        }
        // 站点一次给全时，第二页就没有新图了。
        if (added === 0) break;
      }
      if (urls.length === 0) throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('WeebCentral 上没有这个页面');
    if (!res.ok) {
      // Cloudflare 偶尔拦一下，提示比空白页好懂。
      if (res.status === 403 || res.status === 503) {
        throw SourceError.network('WeebCentral 返回了 ' + res.status + '，可能被站点临时拦截，过一会儿再试');
      }
      throw SourceError.network('WeebCentral 返回了 ' + res.status);
    }
    const body = res.text();
    if (body.indexOf('Attention Required') >= 0 && body.indexOf('<img') < 0) {
      throw SourceError.network('WeebCentral 触发了站点的人机验证，过一会儿再试');
    }
    return body;
  }

  offset(page) {
    return Math.max(0, (page - 1) * PAGE_SIZE);
  }

  /** comicId 是 `{seriesId}/{slug}`，拼出详情页路径。 */
  seriesPath(id) {
    const parts = this.seriesParts(id);
    return '/series/' + parts.join('/');
  }

  /** 目录接口的路径。站点只认 /series/{id}/full-chapter-list，带别名会 404。 */
  chapterListPath(id) {
    return '/series/' + this.seriesParts(id)[0] + '/full-chapter-list';
  }

  seriesParts(id) {
    const text = String(id || '').trim().replace(/^\/+/, '').replace(/^series\//, '');
    const parts = text.split('/').filter((part) => !!part);
    if (parts.length === 0) throw SourceError.parse('缺少作品 id');
    return parts;
  }

  async list(sort, page) {
    const html = await this.page('/search/data?text=&limit=' + PAGE_SIZE + '&offset=' + this.offset(page) +
      '&sort=' + encodeURIComponent(sort.sort) + '&order=' + sort.order);
    return { comics: parseItems(html) };
  }
}

registerSource(WeebCentral);
