/*
 * 咚漫内容源（Hako 内置）
 *
 * 咚漫是 LINE Webtoon 的简体中文站，正版条漫，免费章节不用登录就能看，国内可以直连。
 * 站点是服务端渲染的 HTML，接口不对外，所以这里按页面结构解析：
 * - 每日更新：GET /dailySchedule（一次给全站作品，本地分页）
 * - 人气榜：GET /top
 * - 搜索：GET /search?keyword=&page=
 * - 详情：GET /episodeList?titleNo={id}，目录分页在 /{题材}/{slug}/list?title_no=&page=
 * - 图片：GET /{题材}/{slug}/{话名}/viewer?title_no=&episode_no=
 */

const SITE = 'https://www.dongmanmanhua.cn';

// 每日更新一次返回上千部，按这个大小在本地分页，免得一页塞太多。
const LOCAL_PAGE_SIZE = 48;
// 目录分页的保底上限，防止站点异常时一直翻。
const MAX_EPISODE_PAGES = 40;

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

/** 去掉标签，`<br>` 当成换行。 */
function toText(html) {
  return decodeEntities(String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]*>/g, ' '));
}

/** 压成一行：列表里的标题、作者用。 */
function oneLine(html) {
  return toText(html).replace(/\s+/g, ' ').trim();
}

/** 保留换行，只把连续空白收紧：简介用。 */
function paragraph(html) {
  return toText(html)
    .split('\n')
    .map((line) => line.replace(/[ \t\u00a0]+/g, ' ').trim())
    .filter((line) => !!line)
    .join('\n')
    .trim();
}

/** `//www.dongmanmanhua.cn/...` 补成完整地址，相对地址按站点根补。 */
function absolute(href) {
  const link = String(href || '').trim();
  if (!link) return '';
  if (/^https?:\/\//i.test(link)) return link;
  if (link.indexOf('//') === 0) return 'https:' + link;
  return SITE + (link.charAt(0) === '/' ? link : '/' + link);
}

/**
 * 取目录分页用的作品前缀，例如 /HEALING/qujianmamadelushang/。
 * 优先用页面自己的分页链接（站点把地址写得很直白），没有再按话页地址退两级。
 */
function listPrefix(html, chapterUrl) {
  const link = /href="([^"]*?\/list\?title_no=\d+[^"]*)"/.exec(String(html || ''));
  if (link) {
    const path = link[1].replace(/^https?:\/\/[^/]+/i, '').replace(/^\/\//, '/');
    const cut = path.indexOf('list?');
    if (cut > 0) return path.slice(0, cut);
  }
  const match = /^https?:\/\/[^/]+(\/[^?#]*)/.exec(String(chapterUrl || ''));
  if (!match) return '';
  const segments = match[1].split('/').filter((part) => !!part);
  return segments.length >= 2 ? '/' + segments.slice(0, 2).join('/') + '/' : '';
}

/** 匹配第一个分组的文字，没有时返回空串。 */
function group(pattern, text) {
  const match = pattern.exec(String(text || ''));
  return match && match[1] !== undefined ? match[1] : '';
}

/** 封面地址里的缩放参数去掉，换成原图。 */
function originalCover(url) {
  return String(url || '').replace(/\?x-oss-process=[^"')]*/i, '').trim();
}

/**
 * 解析一页作品列表。站点各处的列表都是「li > a(href 带 title_no) > 封面 + 标题/作者/题材」，
 * 所以按 li 切片解析，缺少标题的条目直接跳过。
 */
function parseList(html) {
  const comics = [];
  const seen = {};
  for (const chunk of String(html || '').split(/<li[\s>]/)) {
    const link = /<a[^>]+href="([^"]*title_no=(\d+)[^"]*)"/.exec(chunk);
    if (!link) continue;
    const id = link[2];
    if (seen[id]) continue;
    const title = oneLine(group(/<p class="subj">([\s\S]*?)<\/p>/, chunk));
    if (!title) continue;
    seen[id] = true;
    const genre = oneLine(group(/<p class="genre[^"]*">([\s\S]*?)<\/p>/, chunk));
    comics.push(new Comic({
      id: id,
      title: title,
      subtitle: oneLine(group(/<p class="author">([\s\S]*?)<\/p>/, chunk)) || undefined,
      cover: originalCover(group(/<img[^>]+src="([^"]+)"/, chunk)) || undefined,
      tags: genre ? [genre] : undefined,
      url: absolute(link[1]),
    }));
  }
  return comics;
}

/**
 * 搜索页里有两处同样的列表：上面是搜索结果，下面是固定的推荐位。
 * 只取第一处，否则每页都会混进同样的推荐作品，翻页也停不下来。
 */
function resultsBlock(html) {
  const text = String(html || '');
  const opening = /<ul[^>]*class="[^"]*lst_type1[^"]*"[^>]*>/;
  const match = opening.exec(text);
  if (!match) return text;
  const rest = text.slice(match.index + match[0].length);
  const next = opening.exec(rest);
  return next ? rest.slice(0, next.index) : rest;
}

/** 解析详情页的标题、封面、简介、作者、题材和评分。 */
function parseInfo(html) {
  const text = String(html || '');
  const title = oneLine(group(/<h1 class="subj">([\s\S]*?)<\/h1>/, text));
  const cover = originalCover(group(/<div class="detail_body"[^>]*style="[^"]*url\(([^)]+)\)/i, text));
  const summary = paragraph(group(/<p class="summary">([\s\S]*?)<\/p>/, text));
  const author = oneLine(group(/<span class="author">([^<]*)/, text));
  const genres = [];
  const genrePattern = /<h2 class="genre[^"]*">([\s\S]*?)<\/h2>/g;
  let match;
  while ((match = genrePattern.exec(text)) !== null) {
    const name = oneLine(match[1]);
    if (name && genres.indexOf(name) < 0) genres.push(name);
  }
  const score = Number(group(/_starScoreAverage[^>]*>([\d.]+)</, text));
  return {
    title: title,
    cover: cover,
    description: summary,
    author: author,
    genres: genres,
    score: isFinite(score) && score > 0 ? score : undefined,
  };
}

/** 解析目录：dongmanmanhua 的每一话都是 li#episode_<话号> > a(viewer 地址)。 */
function parseEpisodes(html) {
  const episodes = [];
  const seen = {};
  for (const chunk of String(html || '').split(/<li[\s>]/)) {
    const number = Number(group(/id="episode_(\d+)"/, chunk));
    if (!number || seen[number]) continue;
    const href = group(/<a[^>]+href="([^"]*viewer\?[^"]*)"/, chunk);
    if (!href) continue;
    seen[number] = true;
    episodes.push({
      number: number,
      url: absolute(href),
      title: oneLine(group(/alt="([^"]*)"/, chunk)) || '第' + number + '话',
    });
  }
  episodes.sort((a, b) => a.number - b.number);
  return episodes;
}

/** 解析话页里的图片：正文图的 img 带 alt="image" 和 data-url，底部的目录缩略图不算。 */
function parseImages(html) {
  const urls = [];
  const pattern = /<img[^>]*>/gi;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const tag = match[0];
    if (tag.indexOf('alt="image"') < 0) continue;
    const url = group(/data-url="([^"]+)"/, tag);
    if (url) urls.push(decodeEntities(url));
  }
  return urls;
}

class Dongmanmanhua extends Source {
  explore = [
    { title: '每日更新', load: (page) => this.daily(page) },
    { title: '人气榜', load: (page) => this.top(page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const html = await this.page('/search?keyword=' + encodeURIComponent(text) + '&page=' + page);
      return { comics: parseList(resultsBlock(html)) };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const html = await this.page('/episodeList?titleNo=' + encodeURIComponent(id));
      const info = parseInfo(html);
      if (!info.title) throw SourceError.parse('咚漫上找不到这部作品');
      const chapters = await this.catalog(id, html);
      const tags = {};
      if (info.genres.length) tags['题材'] = info.genres;
      return new ComicDetails({
        title: info.title,
        cover: info.cover || undefined,
        description: info.description || undefined,
        authors: info.author ? [info.author] : [],
        tags: tags,
        score: info.score,
        url: SITE + '/episodeList?titleNo=' + encodeURIComponent(id),
        chapters: chapters.map((item) => new Chapter({
          id: item.url,
          title: item.title,
          number: item.number,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const html = await this.page(chapterId);
      const urls = parseImages(html);
      if (urls.length === 0) {
        // 需要登录或付费的话页面上是锁图，提示比空白页好懂。
        if (/需要登录|登录后|付费|金币|购买/.test(html)) {
          throw new SourceError('这一话要在咚漫登录或付费后才能看');
        }
        throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
      }
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('咚漫上没有这个页面');
    if (!res.ok) throw SourceError.network('咚漫返回了 ' + res.status);
    return res.text();
  }

  /** 每日更新：站点一次给全站作品，这里取一次后在本地分页。 */
  async daily(page) {
    if (!this.dailyCache) this.dailyCache = parseList(await this.page('/dailySchedule'));
    return this.slice(this.dailyCache, page);
  }

  /** 人气榜只有一页。 */
  async top(page) {
    if (page > 1) return { comics: [], maxPage: 1 };
    const comics = parseList(await this.page('/top'));
    return { comics: comics, maxPage: 1 };
  }

  slice(all, page) {
    const start = (page - 1) * LOCAL_PAGE_SIZE;
    return {
      comics: all.slice(start, start + LOCAL_PAGE_SIZE),
      maxPage: Math.max(1, Math.ceil(all.length / LOCAL_PAGE_SIZE)),
    };
  }

  /**
   * 目录：第一页随详情页给，之后按「作品路径 + list?title_no=&page=」继续翻，
   * 翻到没有新话号为止。
   */
  async catalog(id, firstPage) {
    const episodes = parseEpisodes(firstPage);
    const known = {};
    for (const item of episodes) known[item.number] = true;
    const prefix = listPrefix(firstPage, episodes.length ? episodes[0].url : '');
    if (!prefix) return episodes;
    for (let page = 2; page <= MAX_EPISODE_PAGES; page++) {
      let html;
      try {
        html = await this.page(prefix + 'list?title_no=' + encodeURIComponent(id) + '&page=' + page);
      } catch (error) {
        // 翻过头了站点会返回 404，目录到这里就算取全了。
        break;
      }
      let added = 0;
      for (const item of parseEpisodes(html)) {
        if (known[item.number]) continue;
        known[item.number] = true;
        episodes.push(item);
        added++;
      }
      if (added === 0) break;
    }
    episodes.sort((a, b) => a.number - b.number);
    return episodes;
  }
}

registerSource(Dongmanmanhua);
