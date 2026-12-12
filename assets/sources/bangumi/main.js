/*
 * Bangumi 番组计划 内容源（MangaFlow 内置）
 *
 * 只提供条目目录（浏览、搜索、详情）和追踪（收藏状态、进度、评分），没有漫画正文。
 * 接口文档：https://bangumi.github.io/api/
 * - 搜索：POST /v0/search/subjects
 * - 浏览：GET /v0/subjects?type=1&cat=1001（书籍 / 漫画）
 * - 详情：GET /v0/subjects/{id}
 * - 收藏：GET / POST /v0/users/-/collections/{id}，需要 Access Token
 */

const API = 'https://api.bgm.tv';
const PAGE_SIZE = 20;
const TYPE_BOOK = 1;
const CATEGORY_COMIC = 1001;

// 收藏类型：1 想看 2 看过 3 在看 4 搁置 5 抛弃。书籍类条目对应“读”。
const STATUSES = [
  { value: 1, text: '想读' },
  { value: 3, text: '在读' },
  { value: 2, text: '读过' },
  { value: 4, text: '搁置' },
  { value: 5, text: '抛弃' },
];

/** infobox 的值可能是字符串，也可能是 `[{ k?, v }]`。 */
function infoboxValue(value) {
  if (typeof value === 'string') return value;
  if (Array.isArray(value)) {
    return value
      .map((item) => (item && item.k ? item.k + '：' + item.v : item && item.v))
      .filter((text) => !!text)
      .join('、');
  }
  return value === undefined || value === null ? '' : String(value);
}

class Bangumi extends Source {
  settings = {
    showNsfw: {
      title: '显示 R18 条目',
      description: '需要登录且账号有权限',
      type: 'switch',
      default: false,
    },
  };

  login = {
    loginWithCookies: {
      fields: ['token'],
      validate: async (fields) => {
        const token = (fields.token || '').trim();
        if (!token) return null;
        const res = await Network.get(API + '/v0/me', this.headers(token));
        if (res.status === 401) return null;
        if (!res.ok) throw SourceError.network('Bangumi 返回了 ' + res.status);
        const me = res.json();
        return { token: token, username: me.username, nickname: me.nickname, avatar: me.avatar && me.avatar.large };
      },
    },
    registerWebsite: 'https://next.bgm.tv/demo/access-token',
  };

  explore = [
    { title: '热门', load: (page) => this.searchSubjects('', 'heat', page) },
    { title: '排行', load: (page) => this.browseSubjects('rank', page) },
    { title: '新作', load: (page) => this.browseSubjects('date', page) },
  ];

  search = {
    optionList: [
      { type: 'select', label: '排序', options: ['match-匹配度', 'heat-热度', 'rank-排名', 'score-评分'], default: 'match' },
    ],
    load: async (keyword, options, page) => this.searchSubjects(keyword || '', (options && options[0]) || 'match', page),
  };

  comic = {
    loadInfo: async (id) => {
      const res = await Network.get(API + '/v0/subjects/' + encodeURIComponent(id), this.headers());
      if (res.status === 404) throw SourceError.parse('Bangumi 上找不到这个条目');
      this.check(res);
      return new ComicDetails(this.toDetails(res.json()));
    },
  };

  tracking = {
    statuses: STATUSES,

    search: async (keyword) => {
      const page = await this.searchSubjects(keyword, 'match', 1);
      return page.comics.map((comic) => new TrackSearchItem({
        id: comic.id,
        title: comic.title,
        subtitle: comic.subtitle,
        cover: comic.cover,
        description: comic.description,
      }));
    },

    /** 读取远端的收藏状态；没收藏过返回 null。 */
    pull: async (subjectId) => {
      this.requireLogin();
      const res = await Network.get(API + '/v0/users/-/collections/' + encodeURIComponent(subjectId), this.headers());
      if (res.status === 404) return null;
      this.check(res);
      const json = res.json();
      return {
        status: json.type,
        progress: json.ep_status || 0,
        volumes: json.vol_status || 0,
        score: json.rate || 0,
      };
    },

    /** 写入收藏状态、进度（话数）和评分（0 表示不评分）。不存在时会新建。 */
    push: async (subjectId, track) => {
      this.requireLogin();
      const body = {};
      if (track.status) body.type = track.status;
      if (track.progress !== undefined && track.progress !== null) body.ep_status = Math.max(0, Math.floor(track.progress));
      if (track.score !== undefined && track.score !== null) body.rate = Math.max(0, Math.min(10, Math.round(track.score)));
      const res = await Network.post(
        API + '/v0/users/-/collections/' + encodeURIComponent(subjectId),
        { json: body },
        this.headers(),
      );
      this.check(res);
      return true;
    },
  };

  // ─────────────── 内部方法 ───────────────

  headers(token) {
    const value = token || (this.account && this.account.token);
    return value ? { Authorization: 'Bearer ' + value } : {};
  }

  requireLogin() {
    if (!this.account || !this.account.token) throw SourceError.loginRequired('请先在源设置里填写 Bangumi 的 Access Token');
  }

  check(res) {
    if (res.status === 401) throw SourceError.loginRequired('Bangumi 的 Access Token 无效或已过期');
    if (!res.ok) throw SourceError.network('Bangumi 返回了 ' + res.status);
  }

  async searchSubjects(keyword, sort, page) {
    const filter = { type: [TYPE_BOOK] };
    if (!this.config.showNsfw) filter.nsfw = false;
    const offset = (page - 1) * PAGE_SIZE;
    const res = await Network.post(
      API + '/v0/search/subjects?limit=' + PAGE_SIZE + '&offset=' + offset,
      { json: { keyword: keyword, sort: sort, filter: filter } },
      this.headers(),
    );
    this.check(res);
    return this.toPage(res.json());
  }

  async browseSubjects(sort, page) {
    const offset = (page - 1) * PAGE_SIZE;
    const res = await Network.get(
      API + '/v0/subjects?type=' + TYPE_BOOK + '&cat=' + CATEGORY_COMIC + '&sort=' + sort +
        '&limit=' + PAGE_SIZE + '&offset=' + offset,
      this.headers(),
    );
    this.check(res);
    return this.toPage(res.json());
  }

  toPage(json) {
    const total = json.total || 0;
    return {
      comics: (json.data || []).map((subject) => this.toComic(subject)),
      maxPage: Math.max(1, Math.ceil(total / PAGE_SIZE)),
    };
  }

  cover(subject) {
    const images = subject.images || {};
    return images.common || images.large || images.medium || subject.image || undefined;
  }

  toComic(subject) {
    const rating = subject.rating || {};
    const tags = (subject.tags || []).slice(0, 6).map((tag) => tag.name);
    return new Comic({
      id: String(subject.id),
      title: subject.name_cn || subject.name,
      subtitle: subject.name_cn && subject.name !== subject.name_cn ? subject.name : undefined,
      cover: this.cover(subject),
      tags: tags,
      description: subject.summary || subject.short_summary || undefined,
      score: rating.score || subject.score || undefined,
    });
  }

  toDetails(subject) {
    const rating = subject.rating || {};
    const info = [];
    const authors = [];
    for (const entry of subject.infobox || []) {
      const value = infoboxValue(entry.value);
      if (!value) continue;
      if (entry.key === '中文名' || entry.key === '别名') continue;
      if (entry.key === '作者' || entry.key === '作画' || entry.key === '原作') {
        for (const name of value.split(/[、,，]/)) {
          const trimmed = name.trim();
          if (trimmed && authors.indexOf(trimmed) < 0) authors.push(trimmed);
        }
      }
      info.push({ key: entry.key, value: value });
    }
    if (subject.volumes) info.push({ key: '册数', value: String(subject.volumes) });
    if (subject.eps) info.push({ key: '话数', value: String(subject.eps) });
    if (rating.total) info.push({ key: '评分人数', value: String(rating.total) });
    const collection = subject.collection || {};
    const collected = (collection.doing || 0) + (collection.collect || 0) + (collection.wish || 0);
    if (collected) info.push({ key: '收藏', value: String(collected) + ' 人' });

    const altTitles = [];
    if (subject.name_cn && subject.name !== subject.name_cn) altTitles.push(subject.name);
    return {
      title: subject.name_cn || subject.name,
      subtitle: subject.name_cn ? subject.name : undefined,
      altTitles: altTitles,
      cover: this.cover(subject),
      description: subject.summary || undefined,
      authors: authors,
      tags: { '标签': (subject.tags || []).slice(0, 15).map((tag) => tag.name) },
      url: 'https://bgm.tv/subject/' + subject.id,
      score: rating.score || undefined,
      rank: rating.rank || undefined,
      readable: false,
      chapters: [],
      info: info,
      // 宿主用这些名字到能阅读的源里搜同一部作品。
      extra: { crossSearch: [subject.name_cn, subject.name].filter((name) => !!name) },
    };
  }
}

registerSource(Bangumi);
