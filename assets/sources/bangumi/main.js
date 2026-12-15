/*
 * Bangumi 番组计划 内容源（Hako 内置）
 *
 * 提供条目目录、社区内容和追踪（收藏状态、进度、评分），没有漫画正文。
 * 接口文档：https://bangumi.github.io/api/
 * - 搜索：POST /v0/search/subjects
 * - 浏览：GET /v0/subjects?type=1&cat=1001（书籍 / 漫画）
 * - 详情：GET /v0/subjects/{id}
 * - 收藏：GET / POST /v0/users/-/collections/{id}，需要 Access Token
 */

const API = 'https://api.bgm.tv';
const COMMUNITY = 'https://next.bgm.tv/p1';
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

function nickname(user) {
  return (user && user.nickname) || '匿名';
}

// 将楼中楼排在父楼之后。讨论的第一楼已用作正文，只保留它的子回复。
function communityReplies(rows, firstChildren = []) {
  const result = [];
  function append(row, nested) {
    const state = row.state || 0;
    result.push({
      id: String(row.id), user: nickname(row.user || row.creator), createdAt: row.createdAt,
      state, content: state === 0 ? row.content || '' : '', nested,
    });
    for (const child of row.replies || []) append(child, true);
  }
  for (const child of firstChildren) append(child, true);
  for (const row of rows) append(row, false);
  return result;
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
      { type: 'select', label: '类型', options: ['book-书籍', 'anime-动画', 'light-轻小说'], default: 'book' },
    ],
    load: async (keyword, options, page) => this.searchSubjects(keyword || '', (options && options[0]) || 'match', page, options && options[1]),
  };

  comic = {
    loadInfo: async (id) => {
      const res = await Network.get(API + '/v0/subjects/' + encodeURIComponent(id), this.headers());
      if (res.status === 404) throw SourceError.parse('Bangumi 上找不到这个条目');
      this.check(res);
      return new ComicDetails(this.toDetails(res.json()));
    },
  };

  community = {
    calendar: async () => {
      const res = await Network.get(API + '/calendar');
      this.check(res);
      return res.json();
    },
    info: async (id, section) => {
      if (!['subjects','characters','persons'].includes(section)) throw SourceError.parse('未知栏目');
      const res = await Network.get(API + '/v0/subjects/' + encodeURIComponent(id) + '/' + section);
      this.check(res);
      return res.json();
    },
    episodes: async (id, page) => {
      const res=await Network.get(API+'/v0/episodes?subject_id='+encodeURIComponent(id)+'&type=0&limit=100&offset='+((page-1)*100));
      this.check(res);
      return res.json();
    },
    comments: async (id, page) => {
      const result = await this.communityPage(id, 'comments', page);
      return { total: result.total, data: result.data.map(row => ({
        id: String(row.id), user: (row.user && (row.user.nickname || row.user.username)) || '匿名',
        rate: row.rate || 0, comment: row.comment || '', updatedAt: row.updatedAt
      })) };
    },
    reviews: async (id, page) => {
      const result = await this.communityPage(id, 'reviews', page);
      return { total: result.total, data: result.data.map(({ user, entry }) => ({
        id: String(entry.id), user: nickname(user), title: entry.title || '', summary: entry.summary || '',
        replyCount: entry.replies || 0, updatedAt: entry.updatedAt || entry.createdAt,
      })) };
    },
    review: async (blogId) => {
      const path = '/blogs/' + encodeURIComponent(blogId);
      const [blog, comments] = await Promise.all([this.publicData(path), this.publicData(path + '/comments')]);
      if (!blog || blog.id == null || !Array.isArray(comments)) throw SourceError.parse('无法解析长评');
      return {
        id: String(blog.id), title: blog.title || '', user: nickname(blog.user), createdAt: blog.createdAt,
        content: blog.content || '', replies: communityReplies(comments),
      };
    },
    topics: async (id, page) => {
      const result = await this.communityPage(id, 'topics', page);
      return { total: result.total, data: result.data.map(row => ({
        id: String(row.id), user: nickname(row.creator), title: row.title || '',
        replyCount: row.replyCount || 0, updatedAt: row.updatedAt || row.createdAt,
      })) };
    },
    topic: async (topicId) => {
      const topic = await this.publicData('/subjects/-/topics/' + encodeURIComponent(topicId));
      if (!topic || topic.id == null || !Array.isArray(topic.replies)) throw SourceError.parse('无法解析讨论');
      const [first = {}, ...rest] = topic.replies;
      const state = first.state || 0;
      return {
        id: String(topic.id), title: topic.title || '', user: nickname(topic.creator), createdAt: topic.createdAt,
        state, content: state === 0 ? first.content || '' : '', replies: communityReplies(rest, first.replies || []),
      };
    },
    browse: async (kind, sort, page) => this.browseSubjects(sort, page, kind),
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

  async publicData(path) {
    const res = await Network.get(COMMUNITY + path);
    this.check(res);
    return res.json();
  }

  async communityPage(id, section, page) {
    const offset = (page - 1) * PAGE_SIZE;
    const result = await this.publicData('/subjects/' + encodeURIComponent(id) + '/' + section +
      '?limit=' + PAGE_SIZE + '&offset=' + offset);
    if (!result || !Array.isArray(result.data)) {
      throw SourceError.parse(section === 'comments' ? '无法解析短评' : '无法解析社区列表');
    }
    return result;
  }

  async searchSubjects(keyword, sort, page, kind) {
    const filter = { type: [kind === 'anime' ? 2 : TYPE_BOOK] };
    if (kind === 'light') filter.tag = ['轻小说'];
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

  async browseSubjects(sort, page, kind) {
    const query = kind === 'anime' ? '2' : '1&cat=' + (kind === 'novel' ? 1002 : CATEGORY_COMIC);
    const offset = (page - 1) * PAGE_SIZE;
    const res = await Network.get(
      API + '/v0/subjects?type=' + query + '&sort=' + sort +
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
      extra: { medium: subject.type === 2 ? 'anime' : (subject.platform === '小说' || subject.cat === 1002 ? 'novel' : 'book') },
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
      extra: {
        medium: subject.type === 2 ? 'anime' : (subject.platform === '小说' || subject.cat === 1002 ? 'novel' : 'book'),
        votes: rating.total || 0,
        distribution: rating.count || {},
        crossSearch: [subject.name_cn, subject.name].filter((name) => !!name) },
    };
  }
}

registerSource(Bangumi);
