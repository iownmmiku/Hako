/*
 * 看漫画内容源（Hako 内置）
 *
 * 看漫画（kanman.com）是正版国漫平台，知音漫客的章节页也会跳到这里。国内可直连，免费章节不用登录。
 * - 作品表：GET /api/getComicList/（一次给全站作品，搜索和分类都在本地做）
 * - 详情和目录：GET /api/getcomicinfo_body/?comic_id=
 * - 图片：GET /api/getchapterinfov2?comic_id=&chapter_newid=，章节网页里也有地址，但可能是缓存下来的过期签名
 *
 * 付费章节（price 大于 0）只在目录里标出来，不取图。
 */

const SITE = 'https://www.kanman.com';
const PLATFORM = 'product_id=1&productname=kmh&platformname=pc';
const LOCAL_PAGE_SIZE = 30;
// 作品表的缓存时间。
const LIST_TTL_MS = 30 * 60 * 1000;
// 图片地址带 auth_key，有效期没有公开，按 20 分钟算，过期了重新取一次。
const IMAGE_TTL_MS = 20 * 60 * 1000;

const SORTS = [
  ['', '全部'], ['rexue', '热血'], ['lianai', '恋爱'], ['xuanhuan', '玄幻'], ['shenmo', '神魔'], ['dushi', '都市'],
  ['bazong', '霸总'], ['chuanyue', '穿越'], ['gaoxiao', '搞笑'], ['maoxian', '冒险'], ['gufeng', '古风'],
  ['shenghuo', '生活'], ['jingji', '竞技'], ['dongzuo', '动作'], ['xuanyi', '悬疑'], ['wuxia', '武侠'],
  ['kehuan', '科幻'], ['kongbu', '恐怖'], ['hougong', '后宫'], ['zhanzhen', '战争'], ['mangai', '漫改'],
  ['xixue', '吸血'], ['xiuzhen', '修真'], ['luoli', '萝莉'], ['lishi', '历史'],
];

/** 「gaoxiao,搞笑|luoli,萝莉」转成 [[gaoxiao, 搞笑], ...]。 */
function typePairs(text) {
  return String(text || '')
    .split('|')
    .map((item) => item.split(','))
    .filter((pair) => pair.length === 2 && pair[0] && pair[1]);
}

/** 「第542话1 饮茶」取 542。 */
function chapterNumber(title) {
  const match = /^第?\s*(\d+(?:\.\d+)?)\s*[话話]/.exec(String(title || ''));
  return match ? Number(match[1]) : undefined;
}

function isPaid(chapter) {
  return Number(chapter.price) > 0 || Number(chapter.islock) === 1;
}

class Kanman extends Source {
  explore = [
    { title: '人气', load: (page) => this.browse('', 'hot', '0', page) },
    { title: '最近更新', load: (page) => this.browse('', 'new', '0', page) },
  ];

  category = {
    title: '看漫画',
    parts: [
      { name: '题材', categories: SORTS.map((item) => item[1]), categoryParams: SORTS.map((item) => item[0]) },
    ],
  };

  categoryComics = {
    optionList: [
      { type: 'select', label: '排序', options: ['hot-人气', 'new-最近更新'], default: 'hot' },
      { type: 'select', label: '进度', options: ['0-全部', '1-连载中', '2-已完结'], default: '0' },
    ],
    load: (category, param, options, page) => {
      const sort = param || (SORTS.find((item) => item[1] === category) || [''])[0];
      return this.browse(sort, (options && options[0]) || 'hot', (options && options[1]) || '0', page);
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim().toLowerCase();
      if (!text) return { comics: [], maxPage: 1 };
      const all = await this.all();
      const hit = all.filter((item) => [item.comic_name, item.cartoon_author_list_name, item.PinYin_name]
        .some((field) => String(field || '').toLowerCase().indexOf(text) >= 0));
      return this.slice(hit, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const data = await this.api('/api/getcomicinfo_body/?' + PLATFORM + '&comic_id=' + encodeURIComponent(id));
      if (!data || !data.comic_name) throw SourceError.parse('看漫画上找不到这部作品');
      const types = data.comic_type || {};
      const names = Object.keys(types).map((key) => types[key]);
      // 接口按从新到旧给目录。
      const chapters = (data.comic_chapter || []).slice().reverse();
      return new ComicDetails({
        id: String(id),
        title: data.comic_name,
        cover: this.cover(id),
        description: String(data.comic_desc || '').trim() || undefined,
        authors: data.comic_author ? [String(data.comic_author)] : [],
        tags: names.length ? { 题材: names } : {},
        status: Number(data.comic_status) === 2 ? 'completed' : 'ongoing',
        url: SITE + '/' + encodeURIComponent(id) + '/',
        chapters: chapters.map((item) => new Chapter({
          id: String(item.chapter_newid || item.chapter_id),
          title: (isPaid(item) ? '[付费] ' : '') + item.chapter_name,
          number: chapterNumber(item.chapter_name),
          publishedAt: Number(item.create_date) > 0 ? Number(item.create_date) * 1000 : undefined,
          // 付费章节只能去官网看。
          externalUrl: isPaid(item) ? this.chapterUrl(id, item.chapter_newid || item.chapter_id) : undefined,
        })),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const images = await this.images(comicId, chapterId);
      return images.urls.map((url, index) => new Page({
        index: index,
        url: url,
        extra: { fetchedAt: images.fetchedAt },
      }));
    },

    // 图片地址带签名，会过期：加载前检查，过期了重新取一次。
    resolvePage: async (comicId, chapterId, page) => {
      const fetchedAt = page.extra && page.extra.fetchedAt;
      if (fetchedAt && Date.now() - fetchedAt < IMAGE_TTL_MS) return page;
      const images = await this.images(comicId, chapterId);
      const url = images.urls[page.index];
      if (!url) throw SourceError.parse('这一话的图片数量变了，请重新打开');
      return new Page({ index: page.index, url: url, extra: { fetchedAt: images.fetchedAt } });
    },
  };

  // ─────────────── 内部方法 ───────────────

  async api(path) {
    const res = await Network.get(SITE + path, { referer: SITE + '/' });
    if (!res.ok) throw SourceError.network('看漫画返回了 ' + res.status);
    let json;
    try {
      json = res.json();
    } catch (error) {
      throw SourceError.parse('看漫画返回的不是 JSON');
    }
    if (json.status !== 0) throw new SourceError('看漫画：' + (json.message || '错误 ' + json.status));
    return json.data;
  }

  async images(comicId, chapterId) {
    const data = await this.api('/api/getchapterinfov2?' + PLATFORM + '&comic_id=' + encodeURIComponent(comicId) +
      '&chapter_newid=' + encodeURIComponent(chapterId) + '&isWebp=1&quality=middle');
    const chapter = data && data.current_chapter;
    if (!chapter) throw SourceError.parse('看漫画上没有这一话');
    // 付费章节的数据里也会带图片地址，站点只在界面上加锁。这里按价格判断，价格不是 0 的不取。
    if (Number(chapter.price) !== 0) throw new SourceError('这一话要在看漫画付费后才能看');
    const urls = (chapter.chapter_img_list || []).filter((url) => !!url);
    if (!urls.length) throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
    return { urls: urls, fetchedAt: Date.now() };
  }

  async all() {
    const cached = this.listCache;
    if (cached && Date.now() - cached.at < LIST_TTL_MS) return cached.list;
    const list = (await this.api('/api/getComicList/?' + PLATFORM)) || [];
    this.listCache = { at: Date.now(), list: list };
    return list;
  }

  async browse(sort, order, status, page) {
    const all = await this.all();
    const list = all.filter((item) =>
      (!sort || typePairs(item.cartoon_type_list_name || item.sort_typelist).some((pair) => pair[0] === sort)) &&
      (status === '0' || String(item.comic_status) === status));
    const key = order === 'new'
      ? (item) => Date.parse(item.update_time) || 0
      : (item) => Number(item.renqi) || 0;
    list.sort((a, b) => key(b) - key(a));
    return this.slice(list, page);
  }

  slice(all, page) {
    const start = (page - 1) * LOCAL_PAGE_SIZE;
    return {
      comics: all.slice(start, start + LOCAL_PAGE_SIZE).map((item) => new Comic({
        id: String(item.comic_id),
        title: item.comic_name || '(无标题)',
        subtitle: item.cartoon_author_list_name || undefined,
        cover: this.cover(item.comic_id),
        tags: typePairs(item.sort_typelist).map((pair) => pair[1]),
        status: Number(item.comic_status) === 2 ? 'completed' : 'ongoing',
        description: item.latest_cartoon_topic_name ? '更新至 ' + item.latest_cartoon_topic_name : undefined,
      })),
      maxPage: Math.max(1, Math.ceil(all.length / LOCAL_PAGE_SIZE)),
    };
  }

  chapterUrl(comicId, chapterId) {
    return SITE + '/' + encodeURIComponent(comicId) + '/' + encodeURIComponent(chapterId) + '.html';
  }

  cover(id) {
    return 'https://image.yqmh.com/mh/' + encodeURIComponent(id) + '.jpg-600x800.jpg.webp';
  }
}

registerSource(Kanman);
