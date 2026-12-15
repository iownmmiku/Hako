/*
 * 极速漫画（1kkk.com）内容源（Hako 内置）
 *
 * 和动漫屋同一个后端，免费章节不用登录。正文图不在页面里，要两步：
 * 1. 话页 /ch{n}-{cid}/ 里带签名参数 DM5_VIEWSIGN、DM5_VIEWSIGN_DT、DM5_CID、DM5_MID、DM5_IMAGE_COUNT；
 * 2. 用这些参数调 /chapterfun.ashx?cid=&page=&key=&language=1&gtk=6&_cid=&_mid=&_dt=&_sign=，
 *    返回一段 packer 压过的 JS，解出来是 `pix`（图床前缀）、`key`（图片签名）和这一批文件名。
 *    一次给两页，翻到 DM5_IMAGE_COUNT 为止。
 *
 * 站点只对电脑版 UA 给这套参数，清单里固定了桌面 UA；图片要带当话的 Referer。
 *
 * - 列表：GET /manhua-new/、/manhua-rank/、/manhua-list/
 * - 搜索：GET /search?title=&language=1&page=（顶部一条最佳匹配，下面和列表页同结构）
 * - 详情：GET /manhua{mid}/
 * - 话页：GET /ch{n}-{cid}/
 */

const SITE = 'https://www.1kkk.com';
// chapterfun 一次返回两页，留一倍余量防止漏页。
const MAX_IMAGE_REQUESTS = 120;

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

function chapterNumber(title) {
  const match = /第\s*(\d+(?:\.\d+)?)/.exec(String(title || ''));
  return match ? Number(match[1]) : undefined;
}

/** 列表项：`<h2 class="title"><a href="/manhua{mid}/" title="书名">`，封面在 background-image 里。 */
function parseList(html) {
  const comics = [];
  const seen = {};
  for (const chunk of String(html || '').split(/<li[\s>]/)) {
    const link = /<h2 class="title">\s*<a href="\/manhua(\d+)\/"[^>]*(?:title="([^"]*)")?[^>]*>([\s\S]*?)<\/a>/.exec(chunk);
    if (!link) continue;
    const id = link[1];
    if (seen[id]) continue;
    const title = oneLine(link[2]) || oneLine(link[3]);
    if (!title) continue;
    const cover = group(/background-image:\s*url\(\s*['"]?([^'")]+)['"]?\s*\)/, chunk);
    const latest = oneLine(group(/<p class="chapter">([\s\S]*?)<\/p>/, chunk)).replace(/^最新\s*/, '');
    seen[id] = true;
    comics.push(new Comic({
      id: id,
      title: title,
      cover: cover ? absolute(decodeEntities(cover)) : undefined,
      description: latest || undefined,
      url: SITE + '/manhua' + id + '/',
    }));
  }
  return comics;
}

/** 详情页：标题、状态、题材、简介、目录。 */
function parseInfo(html) {
  const text = String(html || '');
  const title = oneLine(group(/<title>([^<]+)<\/title>/, text)).split('_')[0].replace(/漫画$/, '').trim();
  const status = statusOf(oneLine(group(/状态：\s*(?:<[^>]+>)*([^<]{1,10})/, text)));
  const tags = [];
  const wideTag = /href="\/manhua-[a-z0-9-]+\/"\s*>\s*<span>([^<]+)<\/span>/g;
  let match;
  while ((match = wideTag.exec(text)) !== null) {
    const name = oneLine(match[1]);
    if (name && tags.indexOf(name) < 0) tags.push(name);
  }
  const description = oneLine(descriptionMeta(text)).replace(/^.*?简介[：:]/, '').trim();
  const chapters = [];
  const seen = {};
  // 目录容器里的每一话是 <a href="/ch{n}-{cid}/" title="书名 第 N 话">，页面别处的推荐位也有同样的链接。
  const catalogPattern = /<ul[^>]+class="[^"]*detail-list-select[^"]*"[^>]*>([\s\S]*?)<\/ul>/g;
  let catalog;
  while ((catalog = catalogPattern.exec(text)) !== null) {
    const block = catalog[1];
    const chapterPattern = /href="\/ch(\d+)-(\d+)\/"([^>]*)>/g;
    let item;
    while ((item = chapterPattern.exec(block)) !== null) {
      const id = item[2];
      if (seen[id]) continue;
      seen[id] = true;
      let name = oneLine(group(/title="([^"]*)"/, item[3]));
      if (!name) {
        const rest = block.slice(item.index + item[0].length, item.index + item[0].length + 160);
        const end = rest.indexOf('</a>');
        name = oneLine(end >= 0 ? rest.slice(0, end) : rest);
      }
      chapters.push({ id: id, seq: item[1], title: name || ('第 ' + id + ' 话') });
    }
  }
  return { title: title, status: status, tags: tags, description: description, chapters: chapters };
}

const descMetaFirst = /<meta[^>]*content="([^"]*)"[^>]*name="Description"/i;
const descMetaSecond = /<meta[^>]*name="Description"[^>]*content="([^"]*)"/i;

function descriptionMeta(text) {
  const first = descMetaFirst.exec(String(text || ''));
  if (first) return first[1];
  const second = descMetaSecond.exec(String(text || ''));
  return second ? second[1] : '';
}

/** 话页里给 chapterfun 用的签名参数。 */
function chapterVars(html) {
  const text = String(html || '');
  const number = (pattern) => {
    const value = Number(group(pattern, text));
    return isFinite(value) ? value : 0;
  };
  return {
    cid: group(/DM5_CID=(\d+)/, text),
    mid: group(/DM5_MID=(\d+)/, text),
    count: number(/DM5_IMAGE_COUNT=(\d+)/),
    sign: group(/DM5_VIEWSIGN="([^"]+)"/, text),
    dt: group(/DM5_VIEWSIGN_DT="([^"]+)"/, text),
    coin: number(/DM5_CHAPTERCOIN=(\d+)/),
  };
}

/**
 * chapterfun 返回的是标准 packer（字典用 `|` 分割），解出 `dm5imagefun` 的源码，
 * 里面 `pix` 是图床前缀、`key` 是图片签名、`pvalue` 是这一批文件名。
 */
function unpackPacker(text) {
  const match = /\('([\s\S]*)',(\d+),(\d+),'([^']*)'\.split\('\|'\)/.exec(String(text || ''));
  if (!match) return '';
  const payload = match[1];
  const base = Number(match[2]);
  const count = Number(match[3]);
  const words = match[4].split('|');
  const encode = (n) => (n < base ? '' : encode(Math.floor(n / base))) +
    ((n % base) > 35 ? String.fromCharCode((n % base) + 29) : (n % base).toString(36));
  let out = payload;
  for (let i = count - 1; i >= 0; i--) {
    if (!words[i]) continue;
    out = out.replace(new RegExp('\\b' + encode(i) + '\\b', 'g'), words[i]);
  }
  return out;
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
  const best = /<div class="banner_detail_form">[\s\S]*?<img src="([^"]+)"[\s\S]*?<p class="title">\s*<a href="\/manhua(\d+)\/"[^>]*title="([^"]*)"/.exec(text);
  if (best && oneLine(best[3])) {
    comics.push(new Comic({
      id: best[2],
      title: oneLine(best[3]),
      cover: absolute(decodeEntities(best[1])),
      url: SITE + '/manhua' + best[2] + '/',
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

class Kkk extends Source {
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
      const mid = String(id || '').replace(/\D/g, '');
      if (!mid) throw SourceError.parse('缺少作品 id');
      const html = await this.page('/manhua' + mid + '/');
      const info = parseInfo(html);
      if (!info.title) throw SourceError.parse('极速漫画上找不到这部作品');
      if (info.chapters.length === 0) throw SourceError.parse('这部作品没有公开的章节');
      return new ComicDetails({
        title: info.title,
        description: info.description || undefined,
        tags: info.tags.length ? { '题材': info.tags } : {},
        status: info.status,
        url: SITE + '/manhua' + mid + '/',
        chapters: info.chapters.map((item) => new Chapter({
          // 话页地址是 /ch{序号}-{cid}/，把序号一起带进 id，翻页时不用再查详情。
          id: item.seq + '-' + item.id,
          title: item.title,
          number: chapterNumber(item.title),
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const cid = String(chapterId).replace(/\D/g, '');
      if (!cid) throw SourceError.parse('缺少章节 id');
      const chapter = await this.chapterPage(comicId, chapterId);
      const vars = chapterVars(chapter.html);
      if (!vars.cid || !vars.mid || !vars.sign) throw SourceError.parse('这一话没有可用的取图参数，站点结构可能已经变化');
      if (vars.count <= 0 || vars.coin > 0) throw new SourceError('这一话在极速漫画要付费或登录才能看');
      const urls = [];
      const seen = {};
      const { cid: apiCid, mid, sign, dt } = vars;
      for (let page = 1; page <= vars.count && urls.length < vars.count && page <= MAX_IMAGE_REQUESTS; page++) {
        const query = '/chapterfun.ashx?cid=' + encodeURIComponent(apiCid) +
          '&page=' + page + '&key=&language=1&gtk=6' +
          '&_cid=' + encodeURIComponent(apiCid) + '&_mid=' + encodeURIComponent(mid) +
          '&_dt=' + encodeURIComponent(dt) + '&_sign=' + encodeURIComponent(sign);
        const packed = await this.page(query, chapter.url);
        // 正常情况下是 packer，解不出来时直接用原文（站点改用明文时也能走）。
        const code = unpackPacker(packed) || packed;
        const pix = group(/pix="([^"]+)"/, code);
        // 解出来的是源码字符串，单引号前可能留着转义用的反斜杠。
        const key = group(/key=\\?'([0-9a-f]+)/, code);
        if (!pix) break;
        const files = [];
        const filePattern = /"(\/[^"]+\.(?:jpg|jpeg|png|webp))"/g;
        let match;
        while ((match = filePattern.exec(code)) !== null) files.push(match[1]);
        if (files.length === 0) break;
        for (const file of files) {
          const url = pix + file + '?cid=' + apiCid + (key ? '&key=' + key : '');
          if (seen[url]) continue;
          seen[url] = true;
          urls.push(url);
        }
      }
      if (urls.length === 0) throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
      // 图片必须带当话的 Referer，否则图床拒绝。
      await this.setImageHeaders('https://', { referer: chapter.url });
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path, referer) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const headers = { referer: referer || SITE + '/' };
    const res = await Network.get(url, headers);
    if (res.status === 404) throw SourceError.parse('极速漫画上没有这个页面');
    if (!res.ok) throw SourceError.network('极速漫画返回了 ' + res.status);
    return res.text();
  }

  /** 话页地址：`{序号}-{cid}`；只有 cid 的老数据再从详情目录里反查序号。 */
  async chapterPage(comicId, chapterId) {
    const raw = String(chapterId || '').trim();
    const url = SITE + '/ch' + raw + '/';
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) {
      // 目录只给了 cid 时，从详情页目录里找出带序号的那条。
      const html = await this.page('/manhua' + String(comicId).replace(/\D/g, '') + '/');
      const info = parseInfo(html);
      const cid = raw.replace(/\D/g, '');
      const found = info.chapters.filter((item) => item.id === cid)[0];
      if (!found) throw SourceError.parse('极速漫画上找不到这一话');
      const retryUrl = SITE + '/ch' + found.seq + '-' + cid + '/';
      const retry = await Network.get(retryUrl, { referer: SITE + '/' });
      if (!retry.ok) throw SourceError.network('极速漫画返回了 ' + retry.status);
      return { url: retryUrl, html: retry.text() };
    }
    if (!res.ok) throw SourceError.network('极速漫画返回了 ' + res.status);
    return { url: url, html: res.text() };
  }

  async find(keyword, page) {
    const text = String(keyword || '').trim();
    if (!text) return { comics: [], maxPage: 1 };
    const html = await this.page('/search?title=' + encodeURIComponent(text) + '&language=1&page=' + page);
    return parseSearch(html, text, page);
  }

  async list(path, page) {
    const suffix = page > 1 ? String(page) + '/' : '';
    const html = await this.page(path + suffix);
    return { comics: parseList(html) };
  }
}

registerSource(Kkk);
