/*
 * 再漫画内容源（Hako 内置）
 *
 * 再漫画是原动漫之家漫画站，接口沿用它 App 的 v4 版本，国内可直连，不登录也能看大部分作品。
 * - 最近更新：GET /comic/update/list/0/{page}
 * - 排行：GET /comic/rank/list?rank_type=0&by_time={0 日|1 周|2 月|3 总}&page=
 * - 筛选：GET /comic/filter/list?theme=&cate=&status=&zone=&sortType=&page=&size=20
 * - 搜索：GET /search/index?keyword=&page=&sort=0&size=20
 * - 详情（含章节）：GET /comic/detail/{id}?channel=android
 * - 章节图片：GET /comic/chapter/{comicId}/{chapterId}，图片地址带签名，过一段时间失效
 */

const API = 'https://v4api.zaimanhua.com/app/v1';
const WEB = 'https://manhua.zaimanhua.com/details/';
const PAGE_SIZE = 20;
// 排行接口不给总数，翻到第 10 页为止。
const RANK_PAGES = 10;
// 图片签名的有效期没有公开，按 30 分钟算，过期了重新取一次。
const IMAGE_TTL_MS = 30 * 60 * 1000;

// 题材来自 /comic/filter/classify，去掉了按季度变化的标签。
const THEMES = [
  ['0', '全部'], ['4', '冒险'], ['5', '欢乐向'], ['6', '格斗'], ['7', '科幻'], ['8', '爱情'],
  ['9', '侦探'], ['10', '竞技'], ['11', '魔法'], ['12', '神鬼'], ['13', '校园'], ['14', '惊悚'],
  ['16', '其他'], ['17', '四格'], ['3242', '亲情'], ['3243', '百合'], ['3244', '秀吉'], ['3245', '悬疑'],
  ['3246', '纯爱'], ['3248', '热血'], ['3249', '泛爱'], ['3250', '历史'], ['3251', '战争'], ['3252', '萌系'],
  ['3253', '宅系'], ['3254', '治愈'], ['3255', '励志'], ['3324', '武侠'], ['3325', '机战'], ['3326', '音乐舞蹈'],
  ['3327', '美食'], ['3328', '职场'], ['3365', '西方魔幻'], ['4459', '高清单行'], ['4518', 'TS'], ['5077', '东方'],
  ['5806', '魔幻'], ['5848', '奇幻'], ['6219', '节操'], ['6316', '轻小说'], ['6437', '颜艺'], ['7568', '搞笑'],
  ['7900', '仙侠'], ['13627', '舰娘'], ['17192', '动画'], ['18522', 'AA'], ['23323', '福瑞'], ['23388', '生存'],
  ['30788', '日常'], ['31137', '画集'],
];

const RANK_RANGES = ['0-日榜', '1-周榜', '2-月榜', '3-总榜'];

function statusOf(text) {
  const value = String(text || '');
  if (value.indexOf('完结') >= 0) return 'completed';
  if (value.indexOf('连载') >= 0) return 'ongoing';
  return undefined;
}

function splitTypes(text) {
  return String(text || '')
    .split(/[/,，]/)
    .map((item) => item.trim())
    .filter((item) => !!item);
}

/** 「307话」「连载307」统一写成「第307话」。 */
function chapterTitle(chapter) {
  const name = String(chapter.chapter_name || '').trim();
  if (name) return name;
  const raw = String(chapter.chapter_title || '').trim();
  return raw.replace(/^(?:连载版?)?(\d+(?:\.\d+)?)([话卷])?$/, (_, n, unit) => '第' + n + (unit || '话'));
}

function chapterNumber(title) {
  const match = /^第?\s*(\d+(?:\.\d+)?)\s*[话話]/.exec(title);
  return match ? Number(match[1]) : undefined;
}

class Zaimanhua extends Source {
  settings = {
    quality: {
      title: '图片清晰度',
      type: 'select',
      options: [
        { value: 'hd', text: '高清' },
        { value: 'normal', text: '标准（省流量）' },
      ],
      default: 'hd',
    },
  };

  explore = [
    { title: '最近更新', load: (page) => this.updates(page) },
    { title: '日榜', load: (page) => this.rank('0', page) },
    { title: '周榜', load: (page) => this.rank('1', page) },
    { title: '月榜', load: (page) => this.rank('2', page) },
  ];

  category = {
    title: '再漫画',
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
      { type: 'select', label: '排序', options: ['1-最近更新', '2-人气'], default: '1' },
      {
        type: 'select',
        label: '读者',
        options: ['0-全部', '3262-少年', '3263-少女', '3264-青年', '13626-女青'],
        default: '0',
      },
      { type: 'select', label: '进度', options: ['0-全部', '2309-连载中', '2310-已完结', '29205-短篇'], default: '0' },
      {
        type: 'select',
        label: '地区',
        options: ['0-全部', '2304-日本', '2305-韩国', '2306-欧美', '2307-港台', '2308-内地', '8435-其他'],
        default: '0',
      },
    ],
    load: (category, param, options, page) => {
      const theme = param || (THEMES.find((item) => item[1] === category) || ['0'])[0];
      const pick = (index, fallback) => (options && options[index]) || fallback;
      return this.filter({
        theme: theme,
        sortType: pick(0, '1'),
        cate: pick(1, '0'),
        status: pick(2, '0'),
        zone: pick(3, '0'),
      }, page);
    },
    ranking: {
      options: RANK_RANGES,
      load: (option, page) => this.rank(option || '0', page),
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const data = await this.api('/search/index?keyword=' + encodeURIComponent(text) +
        '&page=' + page + '&sort=0&size=' + PAGE_SIZE);
      const list = (data && data.list) || [];
      return {
        comics: list.map((item) => this.toComic(item)),
        maxPage: Math.max(1, Math.ceil(((data && data.total) || 0) / PAGE_SIZE)),
      };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const data = await this.api('/comic/detail/' + encodeURIComponent(id) + '?channel=android');
      const detail = data && data.data;
      if (!detail || !detail.id) throw SourceError.parse('再漫画上找不到这部作品');
      return new ComicDetails(this.toDetails(detail));
    },

    loadPages: async (comicId, chapterId) => {
      const images = await this.chapterImages(comicId, chapterId, true);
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
      const images = await this.chapterImages(comicId, chapterId, false);
      const url = images.urls[page.index];
      if (!url) throw SourceError.parse('这一话的图片数量变了，请重新打开');
      return new Page({ index: page.index, url: url, extra: { fetchedAt: images.fetchedAt } });
    },
  };

  // ─────────────── 内部方法 ───────────────

  async api(path) {
    const res = await Network.get(API + path);
    if (res.status === 404) throw SourceError.parse('再漫画上找不到这个条目');
    if (!res.ok) throw SourceError.network('再漫画返回了 ' + res.status);
    let json;
    try {
      json = res.json();
    } catch (error) {
      throw SourceError.parse('再漫画返回的不是 JSON');
    }
    if (json.errno !== undefined && json.errno !== 0) {
      throw new SourceError(json.errmsg || '再漫画返回错误 ' + json.errno);
    }
    return json.data;
  }

  async updates(page) {
    const list = (await this.api('/comic/update/list/0/' + page)) || [];
    // 不给总数：返回空列表表示没有下一页。
    return { comics: list.map((item) => this.toComic(item)) };
  }

  async rank(byTime, page) {
    if (page > RANK_PAGES) return { comics: [], maxPage: RANK_PAGES };
    const list = (await this.api('/comic/rank/list?rank_type=0&by_time=' + encodeURIComponent(byTime) +
      '&page=' + page)) || [];
    return { comics: list.map((item) => this.toComic(item)), maxPage: RANK_PAGES };
  }

  async filter(params, page) {
    const query = ['theme', 'cate', 'status', 'zone', 'sortType']
      .map((key) => key + '=' + encodeURIComponent(params[key]))
      .join('&');
    const data = await this.api('/comic/filter/list?' + query + '&page=' + page + '&size=' + PAGE_SIZE);
    const list = (data && data.comicList) || [];
    return {
      comics: list.map((item) => this.toComic(item)),
      maxPage: Math.max(1, Math.ceil(((data && data.totalNum) || 0) / PAGE_SIZE)),
    };
  }

  toComic(item) {
    // 不同接口的 id 字段不一样，值为 0 的那个是占位。
    const id = [item.comic_id, item.id].find((value) => value && String(value) !== '0');
    return new Comic({
      id: String(id),
      title: item.title || item.name || '(无标题)',
      subtitle: item.authors || undefined,
      cover: item.cover || undefined,
      tags: splitTypes(item.types).slice(0, 6),
      status: statusOf(item.status),
      description: item.last_update_chapter_name ? '更新至 ' + item.last_update_chapter_name : undefined,
    });
  }

  toDetails(detail) {
    const names = (list) => (list || []).map((tag) => tag.tag_name).filter((name) => !!name);
    const groups = detail.chapters || [];
    const chapters = [];
    for (const group of groups) {
      // 接口里每组都是新的在前，书架和阅读器要旧的在前。
      const items = (group.data || []).slice().reverse();
      for (const item of items) {
        const title = chapterTitle(item);
        chapters.push(new Chapter({
          id: String(item.chapter_id),
          title: item.canRead === false ? title + '（需登录）' : title,
          volume: groups.length > 1 ? group.title : undefined,
          number: chapterNumber(title),
          publishedAt: item.updatetime || undefined,
        }));
      }
    }
    const info = [];
    if (detail.last_update_chapter_name) info.push({ key: '最新', value: detail.last_update_chapter_name });
    if (detail.subscribe_num) info.push({ key: '订阅', value: String(detail.subscribe_num) });
    if (detail.isHideChapter === 1 && chapters.length === 0) info.push({ key: '章节', value: '应版权方要求已隐藏' });
    const status = statusOf(names(detail.status).join(' '));
    return {
      title: detail.title,
      altTitles: detail.aliasName ? splitTypes(detail.aliasName).filter((name) => name !== detail.title) : [],
      cover: detail.cover || undefined,
      description: detail.description ? String(detail.description).trim() : undefined,
      authors: names(detail.authors),
      tags: { '题材': names(detail.types) },
      status: status || 'unknown',
      url: WEB + detail.id,
      updatedAt: detail.last_updatetime || undefined,
      info: info,
      chapters: chapters,
    };
  }

  /** 取一话的图片地址。[useCache] 为 true 时，签名还没过期就用上次的结果。 */
  async chapterImages(comicId, chapterId, useCache) {
    this.imageCache = this.imageCache || {};
    const hd = this.config.quality !== 'normal';
    const key = chapterId + (hd ? '|hd' : '|normal');
    const cached = this.imageCache[key];
    if (useCache && cached && Date.now() - cached.fetchedAt < IMAGE_TTL_MS) return cached;
    const data = await this.api('/comic/chapter/' + encodeURIComponent(comicId) + '/' + encodeURIComponent(chapterId));
    const chapter = data && data.data;
    if (!chapter) throw SourceError.parse('解析不出这一话的图片');
    if (chapter.canRead === false) {
      throw new SourceError('这一话需要登录再漫画账号才能看，Hako 还不支持登录再漫画');
    }
    const urls = (hd && chapter.page_url_hd && chapter.page_url_hd.length) ? chapter.page_url_hd : chapter.page_url;
    if (!urls || urls.length === 0) throw SourceError.parse('这一话没有图片');
    const result = { urls: urls, fetchedAt: Date.now() };
    this.imageCache[key] = result;
    return result;
  }
}

registerSource(Zaimanhua);
