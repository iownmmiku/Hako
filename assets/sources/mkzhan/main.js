/*
 * 漫客栈内容源（Hako 内置）
 *
 * 漫客栈是正版国漫平台，网页版用的接口返回 JSON，国内可直连，免费章节不用登录。
 * - 筛选：GET /search/filter/?theme_id=&finish={1 连载|2 完结}&is_free=1&order={1 人气|2 更新}&page_num=&page_size=
 * - 搜索：GET /search/keyword/?keyword=&page_num=&page_size=
 * - 详情：GET /comic/info/?comic_id=
 * - 目录：GET /chapter/v1/?comic_id=（一次给全）
 * - 图片：GET /chapter/content/v1/?chapter_id=&comic_id=，付费章节返回「用户未登录」
 */

const API = 'https://comic.mkzcdn.com';
const SITE = 'https://www.mkzhan.com';
const PAGE_SIZE = 20;
// 图片地址带 auth_key，有效期没有公开，按 20 分钟算，过期了重新取一次。
const IMAGE_TTL_MS = 20 * 60 * 1000;

const THEMES = [
  ['0', '全部'], ['1', '霸总'], ['2', '修真'], ['3', '恋爱'], ['4', '校园'], ['5', '冒险'], ['6', '搞笑'],
  ['7', '生活'], ['8', '热血'], ['9', '架空'], ['10', '后宫'], ['12', '玄幻'], ['13', '悬疑'], ['14', '恐怖'],
  ['15', '灵异'], ['16', '动作'], ['17', '科幻'], ['18', '战争'], ['19', '古风'], ['20', '穿越'], ['21', '竞技'],
  ['23', '励志'], ['24', '同人'], ['26', '真人'],
];

/** 接口给的图片是 http 地址，图床支持 https。 */
function https(url) {
  return String(url || '').replace(/^http:\/\//i, 'https://') || undefined;
}

function themeNames(ids) {
  return String(ids || '')
    .split(',')
    .map((id) => (THEMES.find((theme) => theme[0] === id && id !== '0') || [])[1])
    .filter((name) => !!name);
}

/** 「第542话1 饮茶」取 542。 */
function chapterNumber(title) {
  const match = /^第?\s*(\d+(?:\.\d+)?)\s*[话話]/.exec(String(title || ''));
  return match ? Number(match[1]) : undefined;
}

function isPaid(chapter) {
  return String(chapter.is_vip) === '1' || Number(chapter.price) > 0;
}

class Mkzhan extends Source {
  explore = [
    { title: '免费', load: (page) => this.filter({ is_free: '1', order: '1' }, page) },
    { title: '人气', load: (page) => this.filter({ order: '1' }, page) },
    { title: '最近更新', load: (page) => this.filter({ order: '2' }, page) },
  ];

  category = {
    title: '漫客栈',
    parts: [
      {
        name: '题材',
        categories: THEMES.map((theme) => theme[1]),
        categoryParams: THEMES.map((theme) => theme[0]),
      },
    ],
  };

  categoryComics = {
    optionList: [
      { type: 'select', label: '排序', options: ['1-人气', '2-最近更新'], default: '1' },
      { type: 'select', label: '进度', options: ['0-全部', '1-连载中', '2-已完结'], default: '0' },
      { type: 'select', label: '收费', options: ['0-全部', '1-免费'], default: '0' },
    ],
    load: (category, param, options, page) => {
      const theme = param || (THEMES.find((item) => item[1] === category) || ['0'])[0];
      const pick = (index, fallback) => (options && options[index]) || fallback;
      return this.filter({
        theme_id: theme,
        order: pick(0, '1'),
        finish: pick(1, '0'),
        is_free: pick(2, '0'),
      }, page);
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const data = await this.api('/search/keyword/?keyword=' + encodeURIComponent(text) +
        '&page_num=' + page + '&page_size=' + PAGE_SIZE);
      return this.toPage(data);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const key = encodeURIComponent(id);
      const [info, list] = await Promise.all([
        this.api('/comic/info/?comic_id=' + key),
        this.api('/chapter/v1/?comic_id=' + key),
      ]);
      if (!info || !info.title) throw SourceError.parse('漫客栈上找不到这部作品');
      const names = themeNames(info.theme_id);
      return new ComicDetails({
        id: String(id),
        title: info.title,
        cover: https(info.cover),
        description: String(info.content || '').trim() || undefined,
        authors: info.author_title ? [info.author_title] : [],
        tags: names.length ? { 题材: names } : {},
        status: String(info.finish) === '2' ? 'completed' : 'ongoing',
        url: SITE + '/' + key + '/',
        chapters: (Array.isArray(list) ? list : []).map((item) => new Chapter({
          id: String(item.chapter_id),
          title: (isPaid(item) ? '[付费] ' : '') + (item.title || '第' + item.number + '话'),
          number: chapterNumber(item.title),
          publishedAt: Number(item.start_time) > 0 ? Number(item.start_time) * 1000 : undefined,
          // 付费章节只能去官网看。
          externalUrl: isPaid(item) ? SITE + '/' + key + '/' + item.chapter_id + '.html' : undefined,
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

  /** 原样返回 {code, message, data}，由调用处判断 code。 */
  async request(path) {
    const res = await Network.get(API + path, { referer: SITE + '/' });
    if (!res.ok) throw SourceError.network('漫客栈返回了 ' + res.status);
    try {
      return res.json();
    } catch (error) {
      throw SourceError.parse('漫客栈返回的不是 JSON');
    }
  }

  async api(path) {
    const json = await this.request(path);
    const code = String(json.code);
    // 199 是「没有结果」。
    if (code === '199') return null;
    if (code !== '200') throw new SourceError('漫客栈：' + (json.message || '错误 ' + code));
    return json.data;
  }

  async filter(params, page) {
    const query = Object.keys(params)
      .filter((key) => params[key] && params[key] !== '0')
      .map((key) => key + '=' + encodeURIComponent(params[key]))
      .join('&');
    return this.toPage(await this.api('/search/filter/?' + query + '&page_num=' + page + '&page_size=' + PAGE_SIZE));
  }

  toPage(data) {
    const list = (data && data.list) || [];
    return {
      comics: list.map((item) => new Comic({
        id: String(item.comic_id),
        title: item.title || '(无标题)',
        subtitle: item.author_title || undefined,
        cover: https(item.cover),
        tags: themeNames(item.theme_id),
        status: String(item.finish) === '2' ? 'completed' : 'ongoing',
        description: item.chapter_title ? '更新至 ' + item.chapter_title : undefined,
      })),
      maxPage: Math.max(1, Math.ceil((Number(data && data.count) || 0) / PAGE_SIZE)),
    };
  }

  async images(comicId, chapterId) {
    const json = await this.request('/chapter/content/v1/?chapter_id=' + encodeURIComponent(chapterId) +
      '&comic_id=' + encodeURIComponent(comicId) + '&format=1&quality=1&type=1');
    if (String(json.code) !== '200') {
      if (/登录|购买|付费|VIP/i.test(String(json.message || ''))) {
        throw new SourceError('这一话要在漫客栈付费或登录后才能看');
      }
      throw new SourceError('漫客栈：' + (json.message || '错误 ' + json.code));
    }
    const urls = ((json.data && json.data.page) || []).map((item) => https(item.image)).filter((url) => !!url);
    if (!urls.length) throw SourceError.parse('这一话没有图片，站点结构可能已经变化');
    return { urls: urls, fetchedAt: Date.now() };
  }
}

registerSource(Mkzhan);
