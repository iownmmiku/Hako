/*
 * ComicFury 内容源（Hako 内置）
 *
 * 免费网漫托管站，作者自己上传的原创漫画，按单页发布，全部能免费看。
 * 页面都是服务端渲染的 HTML：
 * - 首页：推荐位，卡片上的 a.fpcomictitle 给作品地址，封面图在 /comicavatars/ 下
 * - 搜索：GET /search.php?vr=1&combinedquery={keyword}
 * - 详情：GET /comicprofile.php?url={slug}，章节列表在 /read/{slug}/archive
 * - 图片：GET /read/{slug}/comics/{pageId}，正文图都在 img.comicfury.com/comics/ 下
 */

const SITE = 'https://www.comicfury.com';

function decodeEntities(text) {
  let out = String(text === undefined || text === null ? '' : text);
  out = out.replace(/&#x([0-9a-fA-F]+);/g, (_, code) => String.fromCodePoint(parseInt(code, 16)));
  out = out.replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(parseInt(code, 10)));
  const named = [
    ['&nbsp;', ' '], ['&amp;', '&'], ['&quot;', '"'], ['&#039;', "'"], ['&#39;', "'"],
    ['&lt;', '<'], ['&gt;', '>'], ['&hellip;', '…'],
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

/** 首页推荐卡片：a.fpcomictitle 的名称是书名，地址走 goto.php，封面是 /comicavatars/ 下的图。 */
function parseHome(html) {
  const text = String(html || '');
  const covers = {};
  const imgPattern = /<img[^>]+src="(\/comicavatars\/[^"]+)"[^>]*alt="([^"]*)"/g;
  let img;
  while ((img = imgPattern.exec(text)) !== null) {
    covers[oneLine(img[2])] = absolute(img[1]);
  }
  const comics = [];
  const seen = {};
  const pattern = /<a href="\/goto\.php\?mode=visit&amp;url=([a-z0-9_-]+)"[^>]*class="fpcomictitle"[^>]*>([^<]*)<\/a>/gi;
  let match;
  while ((match = pattern.exec(text)) !== null) {
    const slug = match[1];
    if (seen[slug]) continue;
    const title = oneLine(match[2]);
    if (!title) continue;
    seen[slug] = true;
    comics.push(new Comic({
      id: slug,
      title: title,
      cover: covers[title],
      url: SITE + '/comicprofile.php?url=' + encodeURIComponent(slug),
    }));
  }
  return comics;
}

/** 搜索结果：.webcomic-result-title 给书名和地址，.webcomic-result-avatar 给封面。 */
function parseSearch(html) {
  const text = String(html || '');
  const covers = {};
  const avatarPattern = /<div class="webcomic-result-avatar">\s*<a href="\/comicprofile\.php\?url=([^"]+)">\s*<img src="([^"]+)"/g;
  let avatar;
  while ((avatar = avatarPattern.exec(text)) !== null) {
    covers[avatar[1]] = absolute(avatar[2]);
  }
  const comics = [];
  const seen = {};
  const pattern = /<div class="webcomic-result-title" title="([^"]+)"[^>]*>\s*<a href="\/comicprofile\.php\?url=([^"]+)"/g;
  let match;
  while ((match = pattern.exec(text)) !== null) {
    const slug = decodeEntities(match[2]);
    if (seen[slug]) continue;
    const title = oneLine(match[1]);
    seen[slug] = true;
    comics.push(new Comic({
      id: slug,
      title: title,
      cover: covers[slug],
      url: SITE + '/comicprofile.php?url=' + encodeURIComponent(slug),
    }));
  }
  return comics;
}

/** 详情页：作者名块给书名，下面 em 给简介，头像图当封面。 */
function parseProfile(html) {
  const text = String(html || '');
  const title = oneLine(group(/<div class="authorname">\s*([\s\S]*?)<br\s*\/?>/i, text))
    || oneLine(group(/<title>([^<]+)<\/title>/, text)).split(' - ')[0].trim();
  const description = oneLine(group(/<div class="username-and-title">[\s\S]{0,400}?<\/div>\s*<em>([\s\S]*?)<\/em>/, text));
  const cover = absolute(group(/<div class="profile-avatar">\s*<img src="([^"]+)"/, text));
  return { title: title, description: description, cover: cover };
}

/** 归档页：每页一条 /read/{slug}/comics/{id}，标题在 .archive-comic-title。 */
function parseArchive(html) {
  const chapters = [];
  const seen = {};
  const pattern = /<a href="\/read\/[^"]+\/comics\/(\d+)">\s*<div class="archive-comic">([\s\S]{0,400}?)<\/div>\s*<\/a>/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const id = match[1];
    if (seen[id]) continue;
    const title = oneLine(group(/<span class="archive-comic-title">([\s\S]*?)<\/span>/, match[2])) || ('Page ' + id);
    seen[id] = true;
    chapters.push({ id: id, title: title });
  }
  return chapters;
}

/** 漫画页的正文图：img.comicfury.com/comics/ 下的图都在 is--image-segment 里。 */
function parseImages(html) {
  const urls = [];
  const seen = {};
  const pattern = /<img[^>]+src="(https?:\/\/img\.comicfury\.com\/comics\/[^"]+)"/g;
  let match;
  while ((match = pattern.exec(String(html || ''))) !== null) {
    const url = decodeEntities(match[1]);
    if (seen[url]) continue;
    seen[url] = true;
    urls.push(url);
  }
  return urls;
}

class ComicFury extends Source {
  explore = [
    { title: '推荐', load: (page) => this.home(page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const html = await this.page('/search.php?vr=1&combinedquery=' + encodeURIComponent(text));
      return { comics: parseSearch(html) };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const slug = String(id || '').trim();
      if (!slug) throw SourceError.parse('缺少作品 id');
      const profile = await this.page('/comicprofile.php?url=' + encodeURIComponent(slug));
      const info = parseProfile(profile);
      if (!info.title) throw SourceError.parse('ComicFury 上找不到这部作品');
      const archive = await this.page('/read/' + encodeURIComponent(slug) + '/archive');
      const chapters = parseArchive(archive);
      if (chapters.length === 0) throw SourceError.parse('这部作品还没有可读的页面');
      return new ComicDetails({
        title: info.title,
        cover: info.cover || undefined,
        description: info.description || undefined,
        url: SITE + '/comicprofile.php?url=' + encodeURIComponent(slug),
        chapters: chapters.map((item) => new Chapter({ id: item.id, title: item.title })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const html = await this.page('/read/' + encodeURIComponent(comicId) + '/comics/' + encodeURIComponent(chapterId));
      const urls = parseImages(html);
      if (urls.length === 0) throw SourceError.parse('这一页没有图片，站点结构可能已经变化');
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async page(path) {
    const url = /^https?:\/\//i.test(path) ? path : SITE + path;
    const res = await Network.get(url, { referer: SITE + '/' });
    if (res.status === 404) throw SourceError.parse('ComicFury 上没有这个页面');
    if (!res.ok) throw SourceError.network('ComicFury 返回了 ' + res.status);
    return res.text();
  }

  async home(page) {
    if (page > 1) return { comics: [], maxPage: 1 };
    const html = await this.page('/');
    return { comics: parseHome(html), maxPage: 1 };
  }
}

registerSource(ComicFury);
