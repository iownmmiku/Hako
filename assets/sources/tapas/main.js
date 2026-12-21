/*
 * Tapas 内容源（Hako 内置）
 *
 * 英文条漫和网漫平台，大量作者直接发布的免费作品，免费章节不用登录。
 * - 分类：GET story-api.tapas.io/cosmos/api/v1/landing/genre?category_type=COMIC&subtab_id=17&page=（从 0 开始）
 * - 搜索：GET /search?t=COMICS&q=&pageNumber=（HTML）
 * - 详情：GET /series/{id}/info（HTML）
 * - 目录：GET /series/{id}/episodes?page=&sort=OLDEST（JSON 里带 HTML，每页 20 话）
 * - 图片：GET /episode/{id} 里的 img.content__img，地址带限时令牌
 * 标成 mature 的作品不列出来。
 */

const SITE = 'https://tapas.io';
const API = 'https://story-api.tapas.io/cosmos/api/v1/landing/genre';
const PAGE_SIZE = 25;
const SEARCH_PAGE_SIZE = 20;
// 目录最多取这么多页（每页 20 话），防止站点给出异常的总数。
const MAX_EPISODE_PAGES = 60;
// 图片令牌一小时后失效，提前一些重新取。
const IMAGE_TTL_MS = 40 * 60 * 1000;

const ENTITIES = {
  amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', rsquo: '’', lsquo: '‘', rdquo: '”', ldquo: '“',
  hellip: '…', mdash: '—', ndash: '–',
};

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
  return decode(String(html || '').replace(/<[^>]*>/g, '')).replace(/\s+/g, ' ').trim();
}

/** 匹配第一个分组的文字，没有时返回空串。 */
function group(pattern, text) {
  const match = pattern.exec(String(text || ''));
  return match && match[1] !== undefined ? match[1] : '';
}

/** 解析搜索结果。 */
function parseSearch(html) {
  const comics = [];
  for (const chunk of String(html || '').split('<li class="search-item-wrap"').slice(1)) {
    const id = group(/data-series-id="(\d+)"/, chunk);
    const title = oneLine(group(/<p class="title[^"]*">([\s\S]*?)<\/p>/, chunk));
    if (!id || !title || /sp-ico-mature/.test(chunk)) continue;
    comics.push(new Comic({
      id: id,
      title: title,
      subtitle: oneLine(group(/<p class="sub-title[^"]*">[\s\S]*?<a[^>]*>([\s\S]*?)<\/a>/, chunk)) || undefined,
      cover: decode(group(/<img[^>]+src="([^"]+)"/, chunk)) || undefined,
      description: oneLine(group(/<p class="desc[^"]*">([\s\S]*?)<\/p>/, chunk)) || undefined,
    }));
  }
  return comics;
}

/** 解析一页目录。 */
function parseEpisodes(html) {
  const episodes = [];
  for (const chunk of String(html || '').split('<li class="episode-list__item').slice(1)) {
    const id = group(/href="\/episode\/(\d+)"/, chunk);
    if (!id) continue;
    const number = Number(group(/data-scene-number="(\d+)"/, chunk)) || undefined;
    episodes.push({
      id: id,
      number: number,
      title: oneLine(group(/<span class="title__body">([\s\S]*?)<\/span>/, chunk)) || 'Episode ' + number,
      locked: /thumb-overlay--locked|js-early-access/.test(chunk) ||
        /data-is-(?:wait-or-pay|wuf|wuf-plus|charging)="true"/.test(chunk),
    });
  }
  return episodes;
}

/** 解析正文图。 */
function parseImages(html) {
  const tags = String(html || '').match(/<img[^>]*class="content__img[^>]*>/g) || [];
  return tags.map((tag) => decode(group(/data-src="([^"]+)"/, tag))).filter((url) => !!url);
}

class Tapas extends Source {
  explore = [
    { title: 'Popular', load: (page) => this.browse('POPULAR', page) },
    { title: 'New episodes', load: (page) => this.browse('NEWEST_EPISODE', page) },
    { title: 'New series', load: (page) => this.browse('NEWEST_SERIES', page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const html = await this.page('/search?t=COMICS&q=' + encodeURIComponent(text) + '&pageNumber=' + page);
      const total = html.split('<li class="search-item-wrap"').length - 1;
      // 页面上没有总页数：不满一页就是最后一页，否则不给 maxPage，翻到空列表为止。
      return { comics: parseSearch(html), maxPage: total < SEARCH_PAGE_SIZE ? page : undefined };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const key = encodeURIComponent(id);
      const html = await this.page('/series/' + key + '/info');
      const title = oneLine(group(/<p class="title">([\s\S]*?)<\/p>/, html));
      if (!title) throw SourceError.parse('Tapas 上找不到这部作品');
      const genres = [];
      for (const tag of html.match(/<a class="genre-btn[^>]*>[^<]*/g) || []) {
        const name = oneLine(tag);
        if (name && genres.indexOf(name) < 0) genres.push(name);
      }
      const author = oneLine(group(/<a class="creator__item[^>]*>([\s\S]*?)<\/a>/, html));
      const episodes = await this.episodes(key);
      return new ComicDetails({
        id: String(id),
        title: title,
        cover: decode(group(/<meta property="og:image" content="([^"]+)"/, html)) || undefined,
        description: oneLine(group(/<span class="description__body">([\s\S]*?)<\/span>/, html)) || undefined,
        authors: author ? [author] : [],
        tags: genres.length ? { Genre: genres } : {},
        url: SITE + '/series/' + key + '/info',
        chapters: episodes.map((item) => new Chapter({
          id: item.id,
          title: (item.locked ? '[付费] ' : '') + item.title,
          number: item.number,
          // 锁定和提前看的章节只能去官网看。
          externalUrl: item.locked ? SITE + '/episode/' + item.id : undefined,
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

    // 图片令牌会过期：加载前检查，过期了重新取一次。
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
    if (res.status === 404) throw SourceError.parse('Tapas 上没有这个页面');
    if (!res.ok) throw SourceError.network('Tapas 返回了 ' + res.status);
    return res;
  }

  async page(path) {
    return (await this.get(SITE + path)).text();
  }

  async json(url) {
    const res = await this.get(url);
    try {
      return res.json();
    } catch (error) {
      throw SourceError.parse('Tapas 返回的不是 JSON');
    }
  }

  async browse(sort, page) {
    const json = await this.json(API + '?category_type=COMIC&subtab_id=17&size=' + PAGE_SIZE + '&page=' + (page - 1) +
      '&sort_option=' + sort);
    const items = (json.data && json.data.items) || [];
    const paging = (json.meta && json.meta.pagination) || {};
    return {
      comics: items.filter((item) => !item.mature).map((item) => {
        const asset = item.assetProperty || {};
        const cover = asset.bookCoverImage || asset.thumbnailImage || {};
        return new Comic({
          id: String(item.seriesId),
          title: item.title || '(untitled)',
          subtitle: (item.authorList || []).join(', ') || undefined,
          // 接口给的地址没有扩展名，要自己补上。
          cover: cover.path ? cover.path + '.webp' : undefined,
          tags: (item.genreList || []).map((genre) => genre.value).filter((name) => !!name),
          status: item.issueStatus === 'COMPLETED' ? 'completed' : 'ongoing',
        });
      }),
      maxPage: Math.max(1, Math.ceil((Number(paging.totalCount) || 0) / PAGE_SIZE)),
    };
  }

  /** 第一页给出总话数，其余页一起取：几百话的作品一页页翻太慢。 */
  async episodes(key) {
    const load = async (page) => (await this.json(SITE + '/series/' + key + '/episodes?page=' + page +
      '&sort=OLDEST&init_load=0&large=true&last_access=0')).data || {};
    const first = await load(1);
    const paging = first.pagination || {};
    const pages = paging.has_next ? Math.ceil((Number(paging.total) || 0) / (Number(paging.limit) || 20)) : 1;
    const rest = [];
    for (let page = 2; page <= Math.min(pages, MAX_EPISODE_PAGES); page++) rest.push(load(page));
    const seen = {};
    const all = [];
    for (const data of [first].concat(await Promise.all(rest))) {
      for (const item of parseEpisodes(data.body)) {
        if (seen[item.id]) continue;
        seen[item.id] = true;
        all.push(item);
      }
    }
    return all;
  }

  async images(chapterId) {
    const urls = parseImages(await this.page('/episode/' + encodeURIComponent(chapterId)));
    if (!urls.length) throw new SourceError('这一话没有图片，可能要在 Tapas 登录或付费后才能看');
    return { urls: urls, fetchedAt: Date.now() };
  }
}

registerSource(Tapas);
