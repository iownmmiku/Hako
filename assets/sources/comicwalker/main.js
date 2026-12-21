/*
 * カドコミ（Comic Walker，KADOKAWA）内容源（Hako 内置）
 *
 * 用官网网页自己调用的公开 JSON 接口（不需要登录或密钥）：
 * - 排行：GET /api/ranking?limit=&offset=
 * - 新着：GET /api/comics/new?limit=&offset=
 * - 搜索：GET /api/search/keywords?keywords=&limit=&offset=
 * - 详情 / 目录：GET /api/contents/details/work?workCode={code}
 *   （work 是作品信息，firstEpisodes / latestEpisodes 是各话列表）
 * - 章节：网页上的图片有防复制保护，应用里不加载图片，每话带 externalUrl，点开用浏览器到官网看
 */

const SITE = 'https://comic-walker.com';
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const PAGE_SIZE = 30;
const MAX_RANKING_PAGES = 20;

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

function oneLine(html) {
  return decodeEntities(String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, ' '))
    .replace(/\s+/g, ' ')
    .trim();
}

function paragraphs(html) {
  return decodeEntities(String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, ''))
    .replace(/\r\n?/g, '\n')
    .replace(/[ \t]+\n/g, '\n')
    .trim();
}

/** 作品代码形如 KC_007161_S；也接受官网的作品链接。 */
function workCodeOf(value) {
  const text = String(value === undefined || value === null ? '' : value).trim();
  const match = /\/detail\/([A-Za-z0-9_]+)/.exec(text) || /^([A-Za-z0-9_]+)$/.exec(text);
  return match ? match[1] : '';
}

function authorNames(list) {
  const names = [];
  for (const author of Array.isArray(list) ? list : []) {
    const name = oneLine(author && author.name);
    if (name && names.indexOf(name) < 0) names.push(name);
  }
  return names;
}

function toComic(item) {
  const code = workCodeOf(item && item.code);
  const title = oneLine(item && item.title);
  if (!code || !title) return null;
  const authors = authorNames(item.authors);
  const labels = (item.internal && Array.isArray(item.internal.labelNames)) ? item.internal.labelNames : [];
  const label = oneLine((item.labelInfo && item.labelInfo.name) || labels[0]);
  return new Comic({
    id: code,
    title: title,
    subtitle: authors.join('・') || undefined,
    cover: item.thumbnail || item.bookCover || undefined,
    description: oneLine(item.catchCopy) || label || undefined,
    url: SITE + '/detail/' + code,
  });
}

function toComics(list) {
  const comics = [];
  const seen = {};
  for (const item of Array.isArray(list) ? list : []) {
    const comic = toComic(item);
    if (!comic || seen[comic.id]) continue;
    seen[comic.id] = true;
    comics.push(comic);
  }
  return comics;
}

function pageCount(total, size, cap) {
  const value = Number(total);
  if (!isFinite(value) || value < 1) return 1;
  const count = Math.ceil(value / size);
  return cap ? Math.min(count, cap) : count;
}

/** firstEpisodes / latestEpisodes 合并去重，按话序正序排。 */
function collectEpisodes(payload, code) {
  const byCode = {};
  const list = [];
  for (const key of ['firstEpisodes', 'latestEpisodes']) {
    const part = payload && payload[key];
    const items = part && Array.isArray(part.result) ? part.result : [];
    for (const episode of items) {
      const episodeCode = String((episode && episode.code) || '');
      if (!/^[A-Za-z0-9_]+$/.test(episodeCode) || byCode[episodeCode]) continue;
      byCode[episodeCode] = true;
      list.push(episode);
    }
  }
  const order = (episode) => {
    const number = Number(episode.internal && episode.internal.episodeNo);
    return isFinite(number) ? number : Number.MAX_SAFE_INTEGER;
  };
  list.sort((a, b) => order(a) - order(b) || String(a.code).localeCompare(String(b.code)));
  return list.map((episode) => {
    const title = [oneLine(episode.title), oneLine(episode.subTitle)].filter((part) => part).join(' ');
    return new Chapter({
      id: String(episode.code),
      // isActive 为 false 的话已经过了网页免费公开期
      title: (episode.isActive === false ? '🔒 ' : '') + (title || episode.code),
      publishedAt: episode.updateDate || undefined,
      externalUrl: SITE + '/detail/' + code + '/episodes/' + episode.code,
    });
  });
}

class ComicWalker extends Source {
  explore = [
    { title: 'ランキング', load: (page) => this.ranking(page) },
    { title: '新着', load: (page) => this.newest(page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const number = Math.max(1, parseInt(page || 1, 10));
      const payload = await this.api('/api/search/keywords?keywords=' + encodeURIComponent(text) +
        '&limit=' + PAGE_SIZE + '&offset=' + (number - 1) * PAGE_SIZE);
      return {
        comics: toComics(payload && payload.result),
        maxPage: pageCount(payload && payload.pagination && payload.pagination.total, PAGE_SIZE),
      };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const code = workCodeOf(id);
      if (!code) throw SourceError.parse('缺少作品 id');
      const payload = await this.api('/api/contents/details/work?workCode=' + encodeURIComponent(code));
      const work = payload && payload.work;
      if (!work || !work.title) throw SourceError.parse('カドコミ上找不到这部作品');
      const chapters = collectEpisodes(payload, code);
      if (!chapters.length) throw SourceError.parse('这部作品暂时没有网页公开的话');

      const authors = authorNames(work.authors);
      const tags = {};
      if (authors.length) tags['作者'] = authors;
      const genre = oneLine(work.genre && work.genre.name);
      if (genre) tags['ジャンル'] = [genre];
      const keywords = [];
      for (const tag of Array.isArray(work.tags) ? work.tags : []) {
        const name = oneLine(tag && tag.name);
        if (name && keywords.indexOf(name) < 0) keywords.push(name);
      }
      if (keywords.length) tags['タグ'] = keywords;
      const status = { ongoing: '連載中', finished: '完結' }[work.serializationStatus];
      if (status) tags['状態'] = [status];

      return new ComicDetails({
        id: code,
        title: oneLine(work.title),
        subtitle: authors.join('・') || undefined,
        cover: work.thumbnail || work.bookCover || undefined,
        description: paragraphs(work.summary) || undefined,
        tags: tags,
        url: SITE + '/detail/' + code,
        chapters: chapters,
      });
    },

    // 每话都带 externalUrl，应用会直接打开官网，不会走到这里。
    loadPages: async () => {
      throw new SourceError('カドコミ的章节请到官网看');
    },
  };

  // ─────────────── 内部方法 ───────────────

  async api(path) {
    const res = await Network.get(SITE + path, {
      'User-Agent': UA,
      Referer: SITE + '/',
      Accept: 'application/json',
      'Accept-Language': 'ja,en;q=0.7',
    });
    if (res.status === 404) throw SourceError.parse('カドコミ上没有这个页面');
    if (!res.ok) throw SourceError.network('カドコミ返回了 ' + res.status);
    try {
      return res.json();
    } catch (error) {
      throw SourceError.parse('カドコミ返回的不是 JSON');
    }
  }

  async ranking(page) {
    const number = Math.max(1, parseInt(page || 1, 10));
    if (number > MAX_RANKING_PAGES) return { comics: [], maxPage: MAX_RANKING_PAGES };
    const payload = await this.api('/api/ranking?limit=' + PAGE_SIZE + '&offset=' + (number - 1) * PAGE_SIZE);
    return {
      comics: toComics(payload && payload.result),
      maxPage: pageCount(payload && payload.total, PAGE_SIZE, MAX_RANKING_PAGES),
    };
  }

  async newest(page) {
    const number = Math.max(1, parseInt(page || 1, 10));
    const payload = await this.api('/api/comics/new?limit=' + PAGE_SIZE + '&offset=' + (number - 1) * PAGE_SIZE);
    return {
      comics: toComics(payload && payload.resources),
      maxPage: pageCount(payload && payload.pagination && payload.pagination.total, PAGE_SIZE),
    };
  }
}

registerSource(ComicWalker);
