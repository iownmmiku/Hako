/*
 * The Duck 内容源（Hako 内置）
 *
 * 英文独立漫画社区（theduckwebcomics.com），作品由作者自己发布，全部免费、不用登录。站点是服务端渲染的 HTML。
 * - 列表和搜索：GET /search/?search=&rating=E&rating=T&genre=&last_update=&page=
 * - 作品：GET /{作品名}/，页码下拉框里有全部页面，从新到旧
 * - 图片：GET /{作品名}/{页面 id}/ 里的 img.page-image，一页一张
 *
 * 一页一话会让目录太长，所以每 20 页合成一话，图片地址等翻到那一页时再取。
 * 只列出全年龄（E）和青少年（T）分级的作品。
 */

const SITE = 'https://www.theduckwebcomics.com';
const PAGES_PER_CHAPTER = 20;
const SEARCH_PAGE_SIZE = 25;
const CATALOG_TTL_MS = 10 * 60 * 1000;

const GENRES = [
  ['', 'All'], ['0', 'Fantasy'], ['1', 'Parody'], ['2', 'Real Life'], ['4', 'Sci-Fi'], ['5', 'Horror'],
  ['6', 'Abstract'], ['8', 'Adventure'], ['9', 'Noir'], ['12', 'Political'], ['13', 'Spiritual'], ['14', 'Romance'],
  ['15', 'Superhero'], ['16', 'Western'], ['17', 'Mystery'], ['18', 'War'], ['19', 'Tribute'],
];

const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' };

function decode(text) {
  return String(text || '').replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (whole, name) => {
    if (name[0] === '#') {
      const code = /^#x/i.test(name) ? parseInt(name.slice(2), 16) : parseInt(name.slice(1), 10);
      return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
    }
    return ENTITIES[name.toLowerCase()] || whole;
  });
}

function oneLine(html) {
  const text = String(html || '').replace(/<br\s*\/?>/gi, ' ').replace(/<[^>]*>/g, '');
  return decode(text).replace(/\s+/g, ' ').trim();
}

/** 匹配第一个分组的文字，没有时返回空串。 */
function group(pattern, text) {
  const match = pattern.exec(String(text || ''));
  return match && match[1] !== undefined ? match[1] : '';
}

function absolute(path) {
  const link = decode(path).trim();
  if (!link) return undefined;
  return /^https?:\/\//i.test(link) ? link : SITE + link;
}

/** 解析列表：每部作品以「封面链接」开头，后面跟标题、作者、分级和简介。 */
function parseList(html) {
  const comics = [];
  const cover = /<a href="\/([^"/]+)\/">\s*<img src="([^"]*)"[^>]*>\s*<\/a>/g;
  const text = String(html || '');
  const heads = [];
  let match;
  while ((match = cover.exec(text)) !== null) {
    heads.push({ id: match[1], cover: match[2], start: match.index, end: cover.lastIndex });
  }
  heads.forEach((head, index) => {
    const body = text.slice(head.end, index + 1 < heads.length ? heads[index + 1].start : undefined);
    const title = oneLine(group(/<a class="size24[^"]*"[^>]*>([\s\S]*?)<\/a>/, body));
    if (!title) return;
    const rating = oneLine(group(/<span class="size10 bold darkgray">([^<]*)<\/span>/, body));
    if (/mature|adult/i.test(rating)) return;
    const summary = oneLine(group(/<p class="comicdescparagraphs">([\s\S]*?)<\/p>/, body));
    comics.push(new Comic({
      id: decode(head.id),
      title: title,
      subtitle: oneLine(group(/href="\/user\/[^"]*">([\s\S]*?)<\/a>/, body)) || undefined,
      cover: absolute(head.cover),
      description: [rating, summary].filter((part) => !!part).join(' · ') || undefined,
    }));
  });
  return comics;
}

/** 解析页码下拉框，返回从旧到新的页面列表。 */
function parseCatalog(html) {
  const select = group(/<select id="page_dropdown"[^>]*>([\s\S]*?)<\/select>/, html);
  const pages = [];
  const option = /<option[^>]*value="(\d+)"[^>]*>([\s\S]*?)<\/option>/g;
  let match;
  while ((match = option.exec(select)) !== null) {
    pages.push({ id: match[1], title: oneLine(match[2]).replace(/^-\s*/, '') });
  }
  return pages.reverse();
}

class TheDuck extends Source {
  explore = [
    { title: 'Updated this week', load: (page) => this.list({ last_update: 'week' }, page) },
    { title: 'All comics', load: (page) => this.list({}, page) },
  ];

  category = {
    title: 'The Duck',
    parts: [
      { name: 'Genre', categories: GENRES.map((item) => item[1]), categoryParams: GENRES.map((item) => item[0]) },
    ],
  };

  categoryComics = {
    optionList: [
      { type: 'select', label: '更新时间', options: ['any-不限', 'week-一周内', 'month-一个月内'], default: 'any' },
    ],
    load: (category, param, options, page) => {
      const genre = param || (GENRES.find((item) => item[1] === category) || [''])[0];
      const updated = (options && options[0]) || 'any';
      return this.list({ genre: genre, last_update: updated === 'any' ? '' : updated }, page);
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      return this.list({ search: text }, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const html = await this.page(this.comicPath(id));
      const title = oneLine(group(/<meta property="og:title" content="([^"]*)"/, html)).replace(/ on The Duck\b.*$/, '');
      const pages = parseCatalog(html);
      if (!title || !pages.length) throw SourceError.parse('The Duck 上找不到这部作品');
      this.remember(id, pages);
      const author = decode(group(/<p class="info"><a href="\/user\/([^"/]+)\/"/, html));
      const chapters = [];
      for (let start = 0; start < pages.length; start += PAGES_PER_CHAPTER) {
        const end = Math.min(start + PAGES_PER_CHAPTER, pages.length);
        // 用第一页的 id 当话的 id：作者往后更新时，前面的分组不会变。
        chapters.push(new Chapter({
          id: pages[start].id,
          title: 'Pages ' + (start + 1) + '–' + end + (pages[start].title ? ' · ' + pages[start].title : ''),
          number: start / PAGES_PER_CHAPTER + 1,
          pageCount: end - start,
        }));
      }
      return new ComicDetails({
        id: String(id),
        title: title,
        cover: absolute(group(/<meta property="og:image" content="([^"]*)"/, html)),
        description: oneLine(group(/<meta name="description" content="([^"]*)"/, html)) || undefined,
        authors: author ? [author] : [],
        url: SITE + this.comicPath(id),
        chapters: chapters,
      });
    },

    // 先给网页地址占位，真正的图片地址由 resolvePage 在翻到那一页时取。
    loadPages: async (comicId, chapterId) => {
      const pages = await this.catalog(comicId);
      const start = pages.findIndex((item) => item.id === String(chapterId));
      if (start < 0) throw SourceError.parse('这一话的页面已经不在目录里了，请刷新详情');
      return pages.slice(start, start + PAGES_PER_CHAPTER).map((item, index) => new Page({
        index: index,
        url: SITE + this.comicPath(comicId) + item.id + '/',
        extra: { pageId: item.id },
      }));
    },

    resolvePage: async (comicId, chapterId, page) => {
      const pageId = page.extra && page.extra.pageId;
      if (!pageId) return page;
      const html = await this.page(this.comicPath(comicId) + encodeURIComponent(pageId) + '/');
      const url = absolute(group(/<img class="page-image"[^>]*src="([^"]+)"/, html));
      if (!url) throw SourceError.parse('这一页没有图片，可能是动画或文字页，请到官网看');
      return new Page({ index: page.index, url: url });
    },
  };

  // ─────────────── 内部方法 ───────────────

  comicPath(id) {
    return '/' + encodeURIComponent(id) + '/';
  }

  async page(path) {
    const res = await Network.get(SITE + path);
    if (res.status === 404) throw SourceError.parse('The Duck 上没有这个页面');
    if (!res.ok) throw SourceError.network('The Duck 返回了 ' + res.status);
    return res.text();
  }

  async list(params, page) {
    const query = ['search=' + encodeURIComponent(params.search || ''), 'rating=E', 'rating=T'];
    if (params.genre) query.push('genre=' + params.genre);
    if (params.last_update) query.push('last_update=' + params.last_update);
    const html = await this.page('/search/?' + query.join('&') + '&page=' + page);
    const total = html.split('class="size24 ').length - 1;
    // 页面上没有总页数：不满一页就是最后一页，否则不给 maxPage，翻到空列表为止。
    return { comics: parseList(html), maxPage: total < SEARCH_PAGE_SIZE ? page : undefined };
  }

  remember(id, pages) {
    this.recent = { id: String(id), at: Date.now(), pages: pages };
  }

  async catalog(id) {
    const recent = this.recent;
    if (recent && recent.id === String(id) && Date.now() - recent.at < CATALOG_TTL_MS) return recent.pages;
    const pages = parseCatalog(await this.page(this.comicPath(id)));
    this.remember(id, pages);
    return pages;
  }
}

registerSource(TheDuck);
