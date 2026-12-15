/*
 * 动漫屋（dm5.com）内容源（Hako 内置）
 *
 * 国内老牌在线漫画站，免费章节不用登录就能看。两个关键点：
 * - 列表、详情、章节目录都是服务端渲染的 HTML，直接按页面结构解析；
 * - 正文图地址写在话页的 data-src 里，带 `?cid=&key=`，而且**只有电脑版 UA 才给**，
 *   手机 UA 拿到的是一个 JS 空壳。清单里固定声明了电脑版 UA。
 *
 * - 列表：GET /manhua-new/、/manhua-rank/、/manhua-list/
 * - 搜索：GET /search?title=&language=1&page=（顶部一条最佳匹配，下面和列表页同结构）
 * - 详情：GET /manhua-{slug}/
 * - 章节：GET /m{cid}/
 */

const SITE = 'https://www.dm5.com';
const PAGE_SIZE = 24;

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

function absolute(href) {
  const link = String(href || '').trim();
  if (!link) return '';
  if (/^https?:\/\//i.test(link)) return link;
  if (link.indexOf('//') === 0) return 'https:' + link;
  return SITE + (link.charAt(0) === '/' ? link : '/' + link);
}

function statusOf(text) {
  const value = String(text || '');
  if (value.indexOf('完结') >= 0) return 'completed';
  if (value.indexOf('连载') >= 0) return 'ongoing';
  return undefined;
}

/** 列表页：作品链接是 /manhua-{slug}/，标题和封面在同一条里。 */
function parseList(html) {
  const comics = [];
  const seen = {};
  for (const chunk of String(html || '').split(/<li[\s>]/)) {
    // 条目骨架：<h2 class="title"><a href="/manhua-{slug}/" title="书名">书名</a></h2>，
    // 封面写在 <p class="mh-cover" style="background-image: url(...)"> 里。
    const link = /<h2 class="title">\s*<a href="\/manhua-([a-z0-9-]+)\/"[^>]*(?:title="([^"]*)")?[^>]*>([\s\S]*?)<\/a>/.exec(chunk);
    if (!link) continue;
    const slug = link[1];
    if (seen[slug]) continue;
    const title = oneLine(link[2]) || oneLine(link[3]);
    if (!title) continue;
    const cover = group(/background-image:\s*url\(\s*['"]?([^'")]+)['"]?\s*\)/, chunk);
    const latest = oneLine(group(/<p class="chapter">([\s\S]*?)<\/p>/, chunk)).replace(/^最新\s*/, '');
    seen[slug] = true;
    comics.push(new Comic({
      id: slug,
      title: title,
      cover: cover ? absolute(decodeEntities(cover)) : undefined,
      description: latest || undefined,
      url: SITE + '/manhua-' + slug + '/',
    }));
  }
  return comics;
}

/** 详情页：标题、状态、题材、简介、目录。 */
function parseInfo(html) {
  const text = String(html || '');
  const rawTitle = oneLine(group(/<title>([^<]+)<\/title>/, text));
  const title = rawTitle.split('_')[0].replace(/漫画$/, '').trim();
  const status = statusOf(oneLine(group(/状态：\s*(?:<[^>]+>)*([^<]{1,10})/, text)));
  const tags = [];
  const tagPattern = /href="\/manhua-[a-z0-9-]+\/"\s*>\s*<span>([^<]+)<\/span>/g;
  let match;
  while ((match = tagPattern.exec(text)) !== null) {
    const name = oneLine(match[1]);
    if (name && tags.indexOf(name) < 0) tags.push(name);
  }
  const description = oneLine(descriptionMeta(text))
    .replace(/^.*?简介[：:]/, '')
    .trim();
  const chapters = [];
  const seen = {};
  // 只认目录容器，页面其他地方（推荐位、最新章节）也有 /m{id}/ 链接，混进来会把目录搞乱。
  const catalogPattern = /<ul[^>]+class="[^"]*detail-list-select[^"]*"[^>]*>([\s\S]*?)<\/ul>/g;
  while ((match = catalogPattern.exec(text)) !== null) {
    const block = match[1];
    const chapterPattern = /href="\/m(\d+)\/"([^>]*)>/g;
    let item;
    while ((item = chapterPattern.exec(block)) !== null) {
      const id = item[1];
      if (seen[id]) continue;
      let name = oneLine(group(/title="([^"]*)"/, item[2]));
      if (!name) {
        const rest = block.slice(item.index + item[0].length, item.index + item[0].length + 160);
        const end = rest.indexOf('</a>');
        name = oneLine(end >= 0 ? rest.slice(0, end) : rest);
      }
      seen[id] = true;
      chapters.push({ id: id, title: name || ('第 ' + id + ' 话') });
    }
  }
  // 目录按页面顺序（站点默认正序）就是阅读顺序，标题多是描述性的，不再自己排序。
  return { title: title, status: status, tags: tags, description: description, chapters: chapters };
}

function chapterNumber(title) {
  const match = /第\s*(\d+(?:\.\d+)?)/.exec(String(title || ''));
  return match ? Number(match[1]) : undefined;
}

/** meta 里 name 和 content 的先后不一定，两种写法都认。 */
function descriptionMeta(text) {
  const first = /<meta[^>]*content="([^"]*)"[^>]*name="Description"/i.exec(String(text || ''));
  if (first) return first[1];
  const second = /<meta[^>]*name="Description"[^>]*content="([^"]*)"/i.exec(String(text || ''));
  return second ? second[1] : '';
}

/** 话页：正文图在 data-src 里，带 cid 和 key。 */
function parseImages(html) {
  const urls = [];
  const seen = {};
  const pattern = /data-src="(https?:[^"]+?\.(?:jpg|jpeg|png|webp)(?:\?[^"]*)?)"/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const url = decodeEntities(match[1]);
    if (url.indexOf('cdndm5') < 0) continue;
    if (seen[url]) continue;
    seen[url] = true;
    urls.push(url);
  }
  return urls;
}

/** 站点搜不到时会改给「相近搜索结果」，内容和关键词无关；标题和关键词一个字都不沾的条目当作无关结果去掉。 */
function sharesText(title, keyword) {
  const lower = String(title || '').toLowerCase();
  // 英文和数字按整词比，中文按单字比；关键词里没有可比的词时不筛。
  const words = (String(keyword || '').toLowerCase().match(/[a-z0-9]{2,}|[^\x00-\x7f]/g) || [])
    .filter((word) => !/[，。、！？：；“”‘’（）《》【】·…—\s]/.test(word));
  return words.length === 0 || words.some((word) => lower.indexOf(word) >= 0);
}

/** 搜索页：顶部一条「最佳匹配」（结构和列表条目不同），下面是和列表页同结构的条目。 */
function parseSearch(html, keyword, page) {
  const text = String(html || '');
  const comics = [];
  const best = /<div class="banner_detail_form">[\s\S]*?<img src="([^"]+)"[\s\S]*?<p class="title">\s*<a href="\/manhua-([a-z0-9-]+)\/"[^>]*title="([^"]*)"/.exec(text);
  if (best && oneLine(best[3])) {
    comics.push(new Comic({
      id: best[2],
      title: oneLine(best[3]),
      cover: absolute(decodeEntities(best[1])),
      url: SITE + '/manhua-' + best[2] + '/',
    }));
  }
  for (const comic of parseList(text)) {
    if (!comics.some((item) => item.id === comic.id)) comics.push(comic);
  }
  const related = comics.filter((comic) => sharesText(comic.title, keyword));
  // 分页栏里有下一页的链接才继续翻；省略 maxPage 时以空列表表示到底。
  const hasNext = new RegExp('/search\\?[^"]*[?&]page=' + (page + 1) + '["&]').test(text);
  return hasNext && related.length ? { comics: related } : { comics: related, maxPage: page };
}

class Dm5 extends Source {
  explore = [
    { title: '最近更新', load: (page) => this.list('/manhua-new/', page) },
    { title: '排行榜', load: (page) => this.list('/manhua-rank/', page) },
    { title: '全部作品', load: (page) => this.list('/manhua-list/', page) },
  ];

  search = {
    load: (keyword, options, page) => this.find(keyword, page),
  };

  comic = {
    loadInfo: async (id) => {
      const slug = String(id || '').trim().replace(/^\/+/, '').replace(/^manhua-/, '').replace(/\/+$/, '');
      if (!slug) throw SourceError.parse('缺少作品 id');
      const html = await this.page('/manhua-' + slug + '/');
      const info = parseInfo(html);
      if (!info.title) throw SourceError.parse('动漫屋上找不到这部作品');
      if (info.chapters.length === 0) throw SourceError.parse('这部作品没有公开的章节');
      return new ComicDetails({
        title: info.title,
        description: info.description || undefined,
        tags: info.tags.length ? { '题材': info.tags } : {},
        status: info.status,
        url: SITE + '/manhua-' + slug + '/',
        chapters: info.chapters.map((item) => new Chapter({
          id: item.id,
          title: item.title,
          number: chapterNumber(item.title),
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const chapterUrl = SITE + '/m' + String(chapterId).replace(/\D/g, '') + '/';
      const html = await this.page(chapterUrl);
      const urls = parseImages(html);
      if (urls.length === 0) {
        if (/需付费|付费后阅读|购买|登录/.test(html)) {
          throw new SourceError('这一话在动漫屋要付费或登录才能看');
        }
        throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
      }
      // 图片必须带这一话的 Referer，否则 CDN 返回 500。
      await this.setImageHeaders('https://', { referer: chapterUrl });
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('动漫屋上没有这个页面');
    if (!res.ok) throw SourceError.network('动漫屋返回了 ' + res.status);
    return res.text();
  }

  async find(keyword, page) {
    const text = String(keyword || '').trim();
    if (!text) return { comics: [], maxPage: 1 };
    const html = await this.page('/search?title=' + encodeURIComponent(text) + '&language=1&page=' + page);
    return parseSearch(html, text, page);
  }

  async list(path, page) {
    // 列表页的翻页地址是 /manhua-new/2/ 这种，先从第 1 页换算出后缀。
    const suffix = page > 1 ? String(page) + '/' : '';
    const html = await this.page(path + suffix);
    return { comics: parseList(html) };
  }
}

registerSource(Dm5);
