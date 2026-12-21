/*
 * GanGan Online 内容源（Hako 内置）
 *
 * 史克威尔艾尼克斯的官方日文漫画站，网页上免费公开的章节不用登录。页面数据都在 __NEXT_DATA__ 里。
 * - 连载表：GET /rensai
 * - 全部作品：GET /search（一次给全，搜索在本地做）
 * - 详情和目录：GET /title/{id}，status 为 2 的章节只能在官方 App 看，为 3 的是下次更新预告
 * - 图片：GET /title/{id}/chapter/{chapterId}
 * 图片和封面地址带签名，约一周后失效。
 */

const SITE = 'https://www.ganganonline.com';
const LOCAL_PAGE_SIZE = 30;
const LIST_TTL_MS = 30 * 60 * 1000;

function absolute(path) {
  const link = String(path || '');
  if (!link) return undefined;
  return /^https?:\/\//i.test(link) ? link : SITE + link;
}

/** 搜索时忽略大小写、全半角和空白。 */
function normalize(text) {
  // 不用 normalize('NFKC')：应用里的 QuickJS 不一定带完整的 Unicode 表。
  return String(text || '')
    .replace(/[\uff01-\uff5e]/g, (ch) => String.fromCharCode(ch.charCodeAt(0) - 0xfee0))
    .replace(/\s+/g, '')
    .toLowerCase();
}

class GanganOnline extends Source {
  explore = [
    { title: '連載', load: async (page) => this.slice(await this.serials(), page) },
    { title: '全作品', load: async (page) => this.slice(await this.titles(), page) },
  ];

  search = {
    load: async (keyword, options, page) => {
      const text = normalize(keyword);
      if (!text) return { comics: [], maxPage: 1 };
      const hit = (await this.titles()).filter((item) =>
        normalize(item.title).indexOf(text) >= 0 || normalize(item.subtitle).indexOf(text) >= 0);
      return this.slice(hit, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const data = await this.next('/title/' + encodeURIComponent(id));
      const info = data.default || data;
      if (!info.titleName) throw SourceError.parse('GanGan Online 上找不到这部作品');
      const chapters = (info.chapters || []).filter((item) => item.id && item.status !== 3);
      return new ComicDetails({
        id: String(id),
        title: info.titleName,
        cover: absolute(info.imageUrl),
        description: String(info.description || '').trim() || undefined,
        authors: info.author ? [String(info.author).replace(/\s+/g, ' ')] : [],
        url: SITE + '/title/' + encodeURIComponent(id),
        // 页面按从新到旧排。
        chapters: chapters.reverse().map((item) => new Chapter({
          id: String(item.id),
          title: (item.status === 2 ? '[App] ' : '') +
            [item.mainText, item.subText].filter((text) => !!text).join(' '),
          externalUrl: item.status === 2 ? SITE + '/title/' + encodeURIComponent(id) : undefined,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      let data;
      try {
        data = await this.next('/title/' + encodeURIComponent(comicId) + '/chapter/' + encodeURIComponent(chapterId));
      } catch (error) {
        if (error.kind === 'network') throw error;
        data = {};
      }
      // 不在公开期的章节会跳回作品页，页面里没有 pages。
      const urls = (data.pages || [])
        .map((item) => absolute(item && item.image && item.image.imageUrl))
        .filter((url) => !!url);
      if (!urls.length) throw new SourceError('这一话不在网页免费公开期内，需要到官方 App 看');
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  async next(path) {
    const res = await Network.get(SITE + path);
    if (res.status === 404) throw SourceError.parse('GanGan Online 上没有这个页面');
    if (!res.ok) throw SourceError.network('GanGan Online 返回了 ' + res.status);
    const match = /<script id="__NEXT_DATA__"[^>]*>([\s\S]*?)<\/script>/.exec(res.text());
    try {
      return JSON.parse(match[1]).props.pageProps.data || {};
    } catch (error) {
      throw SourceError.parse('GanGan Online 的页面结构可能已经变化');
    }
  }

  async cached(key, load) {
    if (!this.lists) this.lists = {};
    const saved = this.lists[key];
    if (saved && Date.now() - saved.at < LIST_TTL_MS) return saved.list;
    const list = await load();
    this.lists[key] = { at: Date.now(), list: list };
    return list;
  }

  serials() {
    return this.cached('serials', async () => {
      const data = await this.next('/rensai');
      return this.collect((data.titleSections || []).map((section) => section.titles));
    });
  }

  titles() {
    return this.cached('titles', async () => {
      const data = await this.next('/search');
      return this.collect((data.sections || []).map((section) => section.titleLinks));
    });
  }

  collect(groups) {
    const seen = {};
    const comics = [];
    for (const item of [].concat(...groups.map((group) => group || []))) {
      if (!item.titleId || seen[item.titleId]) continue;
      seen[item.titleId] = true;
      comics.push(new Comic({
        id: String(item.titleId),
        title: item.name || item.header || '(無題)',
        subtitle: item.author ? String(item.author).replace(/\s+/g, ' ') : undefined,
        cover: absolute(item.imageUrl),
        description: [item.description, item.updated].filter((text) => !!text).join(' · ') || undefined,
      }));
    }
    return comics;
  }

  slice(all, page) {
    const start = (page - 1) * LOCAL_PAGE_SIZE;
    return {
      comics: all.slice(start, start + LOCAL_PAGE_SIZE),
      maxPage: Math.max(1, Math.ceil(all.length / LOCAL_PAGE_SIZE)),
    };
  }
}

registerSource(GanganOnline);
