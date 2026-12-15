/*
 * 漫蛙内容源（Hako 内置）
 *
 * 接口和 Venera 的漫蛙源一致，国内可直连。站点经常换域名，旧域名一般会 301 到新域名。
 * - 列表：POST /api/cate/{分类}，JSON 里给页码、排序和连载状态
 * - 搜索：GET /api/search?keyword=&type=mh&page=&pageSize=
 * - 详情：GET /api/comic/{id}
 * - 章节：GET /api/comic/chapter?comicId=&page=1&pageSize=
 * - 图片：GET /api/comic/image/{chapterId}?page=&page_size=（分页）
 */

const DEFAULT_DOMAIN = 'www.manwacs.cc';
const PAGE_SIZE = 20;
const CHAPTER_PAGE_SIZE = 500;
const IMAGE_PAGE_SIZE = 200;

// 分类名和接口路径。
const CATEGORIES = [
  ['全部', ''], ['热血', 'hotblooded'], ['玄幻', 'xuanhuan'], ['恋爱', 'romance'], ['冒险', 'adventure'],
  ['古风', 'historical'], ['都市', 'urban'], ['穿越', 'transmigration'], ['奇幻', 'fantasy'], ['搞笑', 'comedy'],
  ['少男', 'shounen'], ['战斗', 'action'], ['重生', 'rebirth'], ['逆袭', 'counterattack'], ['爆笑', 'hilarious'],
  ['少年', 'youth'], ['系统', 'system'], ['BL', 'bl'], ['韩漫', 'manhwa'], ['完整版', 'fullversion'],
  ['19r', '19plus'], ['台版', 'taiwanver'],
];

const SORTS = ['0-最近更新', '3-热门', '1-新作', '2-畅销', '4-收藏最多'];
const STATUSES = ['-1-全部', '0-连载中', '1-已完结'];

function splitTags(text) {
  return String(text || '')
    .split(',')
    .map((item) => item.trim())
    .filter((item) => !!item);
}

/** 列表里的漫画只有 url（/comic/123），搜索结果才有 id。 */
function comicIdOf(item) {
  if (item.id !== undefined && item.id !== null) return String(item.id);
  const match = /\/comic\/(\d+)/.exec(String(item.url || ''));
  return match ? match[1] : '';
}

class Manwaba extends Source {
  settings = {
    domain: {
      title: '站点域名',
      description: '打不开时换成漫蛙当前的域名，例如 ' + DEFAULT_DOMAIN,
      type: 'input',
      default: DEFAULT_DOMAIN,
    },
  };

  explore = [
    { title: '最近更新', load: (page) => this.list('', { sort: 0, status: -1 }, page) },
    { title: '热门', load: (page) => this.list('', { sort: 3, status: -1 }, page) },
    { title: '新作', load: (page) => this.list('', { sort: 1, status: -1 }, page) },
    { title: '收藏最多', load: (page) => this.list('', { sort: 4, status: -1 }, page) },
  ];

  category = {
    title: '漫蛙',
    parts: [
      {
        name: '分类',
        categories: CATEGORIES.map((item) => item[0]),
        categoryParams: CATEGORIES.map((item) => item[1]),
      },
    ],
  };

  categoryComics = {
    optionList: [
      { type: 'select', label: '排序', options: SORTS, default: '0' },
      { type: 'select', label: '状态', options: STATUSES, default: '-1' },
    ],
    load: (category, param, options, page) => {
      const slug = param !== null && param !== undefined
        ? param
        : (CATEGORIES.find((item) => item[0] === category) || ['', ''])[1];
      return this.list(slug, {
        sort: Number((options && options[0]) || 0),
        status: Number((options && options[1]) || -1),
      }, page);
    },
  };

  search = {
    load: async (keyword, options, page) => {
      const text = (keyword || '').trim();
      if (!text) return { comics: [], maxPage: 1 };
      const data = await this.get('/search?keyword=' + encodeURIComponent(text) + '&type=mh&page=' + page +
        '&pageSize=' + PAGE_SIZE);
      return {
        comics: ((data && data.list) || []).map((item) => this.toComic(item)),
        maxPage: Math.max(1, Math.ceil(((data && data.total) || 0) / PAGE_SIZE)),
      };
    },
  };

  comic = {
    loadInfo: async (id) => {
      const detail = await this.get('/comic/' + encodeURIComponent(id));
      if (!detail || detail.id === undefined) throw SourceError.parse('漫蛙上找不到这部作品');
      const chapters = await this.loadChapters(id);
      const info = [];
      if (detail.cName) info.push({ key: '最新', value: String(detail.cName) });
      if (detail.collection) info.push({ key: '收藏', value: String(detail.collection) });
      return new ComicDetails({
        title: detail.title,
        altTitles: detail.alias && detail.alias !== detail.title ? [detail.alias] : [],
        cover: detail.cover || undefined,
        description: detail.intro ? String(detail.intro).trim() : undefined,
        authors: splitTags(detail.author),
        tags: { '标签': splitTags(detail.tags) },
        status: detail.status === 1 ? 'completed' : detail.status === 0 ? 'ongoing' : 'unknown',
        url: 'https://' + this.domain + '/comic/' + detail.id,
        updatedAt: detail.editTime || undefined,
        info: info,
        chapters: chapters,
      });
    },

    loadPages: async (comicId, chapterId) => {
      const urls = [];
      // 防御：最多翻 20 页，避免接口异常时无限循环。
      for (let page = 1; page <= 20; page++) {
        const data = await this.get('/comic/image/' + encodeURIComponent(chapterId) + '?page=' + page +
          '&page_size=' + IMAGE_PAGE_SIZE);
        const images = (data && data.images) || [];
        for (const image of images) if (image && image.url) urls.push(image.url);
        const pages = (data && data.pagination && data.pagination.total_pages) || 1;
        if (images.length === 0 || page >= pages) break;
      }
      if (urls.length === 0) throw SourceError.parse('这一话没有图片');
      return urls.map((url, index) => new Page({ index: index, url: url }));
    },
  };

  // ─────────────── 内部方法 ───────────────

  get domain() {
    const value = String(this.config.domain || '').trim()
      .replace(/^https?:\/\//, '')
      .replace(/\/.*$/, '');
    return value || DEFAULT_DOMAIN;
  }

  get api() {
    return 'https://' + this.domain + '/api';
  }

  async get(path) {
    return this.unwrap(await Network.get(this.api + path));
  }

  async post(path, body) {
    let res = await Network.post(this.api + path, { json: body });
    // POST 遇到换域名的 301 不会自动跟随，手动跟一次。
    const location = res.headers && res.headers.location;
    if ([301, 302, 307, 308].indexOf(res.status) >= 0 && location) {
      res = await Network.post(location.indexOf('http') === 0 ? location : 'https://' + this.domain + location,
        { json: body });
    }
    return this.unwrap(res);
  }

  unwrap(res) {
    if (res.status === 404) throw SourceError.parse('漫蛙上找不到这个条目');
    if (!res.ok) {
      throw SourceError.network('漫蛙返回了 ' + res.status + '，打不开的话到源设置里换成新域名');
    }
    let json;
    try {
      json = res.json();
    } catch (error) {
      throw SourceError.parse('漫蛙返回的不是 JSON，可能换了域名，请到源设置里修改');
    }
    if (json.code !== undefined && json.code !== 200) throw new SourceError(json.msg || '漫蛙返回错误 ' + json.code);
    return json.data;
  }

  async list(slug, filter, page) {
    const data = await this.post('/cate' + (slug ? '/' + slug : ''), {
      page: { page: page, pageSize: PAGE_SIZE },
      category: 'comic',
      sort: filter.sort,
      comic: { status: filter.status, day: 0, tag: '' },
      video: { year: 0, typeId: 0, typeId1: 0, area: '', lang: '', status: -1, day: 0 },
      novel: { status: -1, day: 0, sortId: 0 },
    });
    return {
      comics: ((data && data.list) || []).map((item) => this.toComic(item)),
      maxPage: Math.max(1, Math.ceil(((data && data.total) || 0) / PAGE_SIZE)),
    };
  }

  toComic(item) {
    return new Comic({
      id: comicIdOf(item),
      title: item.title || '(无标题)',
      subtitle: item.author || undefined,
      cover: item.cover || item.pic || undefined,
      tags: splitTags(item.tags).slice(0, 6),
      description: item.intro || item.description || undefined,
      status: item.status === 1 ? 'completed' : item.status === 0 ? 'ongoing' : undefined,
    });
  }

  async loadChapters(comicId) {
    const query = (size) => '/comic/chapter?comicId=' + encodeURIComponent(comicId) + '&page=1&pageSize=' + size;
    let json = this.json(await Network.get(this.api + query(CHAPTER_PAGE_SIZE)));
    const total = (json.pagination && json.pagination.total) || 0;
    if (total > (json.data || []).length) json = this.json(await Network.get(this.api + query(total)));
    return (json.data || []).map((item, index) => {
      const title = String(item.title || '').trim() || '第 ' + (index + 1) + ' 话';
      const match = /第\s*(\d+(?:\.\d+)?)\s*[话話]/.exec(title);
      return new Chapter({
        id: String(item.id),
        title: title,
        number: match ? Number(match[1]) : undefined,
        publishedAt: item.createTime || undefined,
        pageCount: item.picCount || undefined,
      });
    });
  }

  /** 章节接口的分页信息在顶层，不能只取 data。 */
  json(res) {
    this.unwrap(res);
    return res.json();
  }
}

registerSource(Manwaba);
