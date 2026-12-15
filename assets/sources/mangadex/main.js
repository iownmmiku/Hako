/*
 * MangaDex 内容源（Hako 内置）
 *
 * 接口文档：https://api.mangadex.org/docs/
 * - 列表与搜索：GET /manga
 * - 详情：GET /manga/{id}
 * - 章节：GET /manga/{id}/feed（每次最多 500 条，分页取全）
 * - 图片：GET /at-home/server/{chapterId}，返回的服务器地址约 15 分钟后失效
 */

const API = 'https://api.mangadex.org';
const COVERS = 'https://uploads.mangadex.org/covers';
const PAGE_SIZE = 20;
// MangaDex 不允许 offset + limit 超过 10000。
const MAX_RESULTS = 10000;
const FEED_LIMIT = 500;
// 图片服务器地址的有效期按 10 分钟算，留出余量。
const AT_HOME_TTL_MS = 10 * 60 * 1000;

// 常见标签的中文名。没收录的标签显示英文原名。
const TAG_NAMES = {
  'Action': '动作', 'Adventure': '冒险', 'Comedy': '喜剧', 'Drama': '剧情', 'Fantasy': '奇幻',
  'Horror': '恐怖', 'Mystery': '悬疑', 'Psychological': '心理', 'Romance': '恋爱',
  'Sci-Fi': '科幻', 'Slice of Life': '日常', 'Sports': '运动', 'Thriller': '惊悚',
  'Tragedy': '悲剧', 'Historical': '历史', 'Isekai': '异世界', 'Mecha': '机甲',
  'Medical': '医疗', 'Philosophical': '哲学', 'Superhero': '超级英雄', 'Wuxia': '武侠',
  'Crime': '犯罪', 'Magical Girls': '魔法少女', 'Boys\' Love': '耽美', 'Girls\' Love': '百合',
  'School Life': '校园', 'Martial Arts': '武术', 'Magic': '魔法', 'Monsters': '怪物',
  'Supernatural': '超自然', 'Survival': '生存', 'Time Travel': '穿越时空', 'Vampires': '吸血鬼',
  'Zombies': '丧尸', 'Demons': '恶魔', 'Ghosts': '幽灵', 'Military': '军事', 'Music': '音乐',
  'Cooking': '料理', 'Office Workers': '职场', 'Harem': '后宫', 'Reverse Harem': '逆后宫',
  'Reincarnation': '转生', 'Video Games': '电子游戏', 'Virtual Reality': '虚拟现实',
  'Post-Apocalyptic': '末日', 'Samurai': '武士', 'Ninja': '忍者', 'Police': '警察',
  'Mafia': '黑帮', 'Animals': '动物', 'Aliens': '外星人', 'Gyaru': '辣妹', 'Delinquents': '不良',
  'Villainess': '恶役千金', 'Traditional Games': '传统游戏', 'Genderswap': '性转',
  'Crossdressing': '女装/男装', 'Loli': '萝莉', 'Shota': '正太', 'Incest': '近亲',
  'Monster Girls': '怪物娘', 'Gore': '血腥', 'Sexual Violence': '性暴力',
  'Oneshot': '短篇', 'Web Comic': '网络漫画', 'Long Strip': '条漫', 'Full Color': '全彩',
  '4-Koma': '四格', 'Anthology': '合集', 'Doujinshi': '同人', 'Adaptation': '改编',
  'Official Colored': '官方上色', 'Fan Colored': '粉丝上色', 'Award Winning': '获奖作品',
  'Self-Published': '自出版', 'User Created': '用户创作',
};

const TAG_GROUPS = { genre: '类型', theme: '题材', format: '格式', content: '内容' };

const STATUS = { ongoing: 'ongoing', completed: 'completed', hiatus: 'hiatus', cancelled: 'cancelled' };

const LANGUAGE_NAMES = {
  'zh': '简中', 'zh-hk': '繁中', 'en': '英', 'ja': '日', 'ko': '韩', 'ja-ro': '日（罗马音）',
};

/** 拼查询串。值为数组时按 `key[]=a&key[]=b` 展开；值为 null/undefined 的键跳过。 */
function query(params) {
  const parts = [];
  for (const key of Object.keys(params)) {
    const value = params[key];
    if (value === undefined || value === null || value === '') continue;
    if (Array.isArray(value)) {
      for (const item of value) {
        parts.push(encodeURIComponent(key + '[]') + '=' + encodeURIComponent(String(item)));
      }
    } else {
      parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(String(value)));
    }
  }
  return parts.join('&');
}

/** 从 `{ lang: text }` 里按偏好取一个文字。 */
function pickLocalized(map, preferred) {
  if (!map) return null;
  for (const lang of preferred) {
    if (map[lang]) return map[lang];
  }
  const keys = Object.keys(map);
  return keys.length ? map[keys[0]] : null;
}

function relation(item, type) {
  return (item.relationships || []).filter((rel) => rel.type === type);
}

class MangaDex extends Source {
  settings = {
    lang: {
      title: '章节语言',
      type: 'select',
      options: [
        { value: 'zh,zh-hk', text: '中文（简体 + 繁体）' },
        { value: 'zh', text: '简体中文' },
        { value: 'zh-hk', text: '繁体中文' },
        { value: 'en', text: 'English' },
        { value: 'ja', text: '日本語' },
        { value: 'all', text: '全部语言' },
      ],
      default: 'zh,zh-hk',
    },
    contentRating: {
      title: '内容分级',
      type: 'select',
      options: [
        { value: 'safe', text: '仅全年龄' },
        { value: 'safe,suggestive', text: '全年龄 + 轻微擦边' },
        { value: 'safe,suggestive,erotica', text: '包含成人向' },
        { value: 'safe,suggestive,erotica,pornographic', text: '全部（含 18 禁）' },
      ],
      default: 'safe,suggestive',
    },
    dataSaver: {
      title: '省流模式',
      description: '使用 MangaDex 压缩过的图片，清晰度较低但省流量',
      type: 'switch',
      default: false,
    },
    coverQuality: {
      title: '封面清晰度',
      type: 'select',
      options: [
        { value: '256', text: '标准' },
        { value: '512', text: '高清' },
      ],
      default: '256',
    },
  };

  explore = [
    { title: '最近更新', load: (page) => this.listManga({ 'order[latestUploadedChapter]': 'desc' }, page) },
    { title: '热门', load: (page) => this.listManga({ 'order[followedCount]': 'desc' }, page) },
    { title: '高分', load: (page) => this.listManga({ 'order[rating]': 'desc' }, page) },
    { title: '新上架', load: (page) => this.listManga({ 'order[createdAt]': 'desc' }, page) },
  ];

  search = {
    optionList: [
      {
        type: 'select',
        label: '排序',
        options: [
          'relevance-相关度',
          'followedCount-关注数',
          'rating-评分',
          'latestUploadedChapter-最近更新',
          'createdAt-新上架',
          'year-年份',
        ],
        default: 'relevance',
      },
      {
        type: 'select',
        label: '状态',
        options: ['any-全部', 'ongoing-连载中', 'completed-已完结', 'hiatus-休刊', 'cancelled-已腰斩'],
        default: 'any',
      },
      {
        type: 'select',
        label: '受众',
        options: ['any-全部', 'shounen-少年', 'shoujo-少女', 'seinen-青年', 'josei-女性'],
        default: 'any',
      },
    ],
    load: async (keyword, options, page) => {
      let sort = (options && options[0]) || 'relevance';
      // 按相关度排序必须带关键词。
      if (sort === 'relevance' && !(keyword && keyword.trim())) sort = 'followedCount';
      const status = options && options[1];
      const demographic = options && options[2];
      const title = keyword ? keyword.trim() : '';
      const result = await this.listManga(
        {
          title: title || undefined,
          ['order[' + sort + ']']: 'desc',
          'status': status && status !== 'any' ? [status] : undefined,
          'publicationDemographic': demographic && demographic !== 'any' ? [demographic] : undefined,
        },
        page,
      );
      // 只是被语言条件筛空了时说清楚：不少作品（海贼王、芙莉莲等）在 MangaDex 上没有中文翻译。
      if (page === 1 && title && result.comics.length === 0 && this.languages) {
        const any = await this.api('/manga?' + query({ limit: 1, title: title, contentRating: this.contentRatings }));
        if (any && any.total > 0) {
          throw new SourceError('MangaDex 上有 ' + any.total + ' 部相关作品，但没有所选语言的翻译。' +
            '可以在源设置的「章节语言」里改成 English 或「全部语言」再搜');
        }
      }
      return result;
    },
  };

  comic = {
    loadInfo: async (id) => {
      const json = await this.api('/manga/' + encodeURIComponent(id) + '?' + query({
        includes: ['cover_art', 'author', 'artist'],
      }));
      const details = this.toDetails(json.data);
      details.chapters = await this.loadChapters(id);
      return new ComicDetails(details);
    },

    loadPages: async (comicId, chapterId) => {
      const server = await this.atHome(chapterId, true);
      const files = server.files;
      return files.map((file, index) => new Page({
        index: index,
        url: server.baseUrl + '/' + server.mode + '/' + server.hash + '/' + file,
        extra: { file: file, fetchedAt: server.fetchedAt },
      }));
    },

    // 图片服务器地址会过期：加载前检查，过期了就重新要一个服务器。
    resolvePage: async (comicId, chapterId, page) => {
      const fetchedAt = page.extra && page.extra.fetchedAt;
      if (fetchedAt && Date.now() - fetchedAt < AT_HOME_TTL_MS) return page;
      const server = await this.atHome(chapterId, false);
      const file = (page.extra && page.extra.file) || server.files[page.index];
      return new Page({
        index: page.index,
        url: server.baseUrl + '/' + server.mode + '/' + server.hash + '/' + file,
        extra: { file: file, fetchedAt: server.fetchedAt },
      });
    },
  };

  // ─────────────── 内部方法 ───────────────

  get languages() {
    const value = this.config.lang || 'zh,zh-hk';
    return value === 'all' ? null : value.split(',');
  }

  get contentRatings() {
    return (this.config.contentRating || 'safe,suggestive').split(',');
  }

  async api(path) {
    const res = await Network.get(API + path);
    if (res.status === 404) throw SourceError.parse('MangaDex 上找不到这个条目');
    if (res.status === 429) throw SourceError.network('请求太频繁，被 MangaDex 限流了，请稍后再试');
    if (!res.ok) throw SourceError.network('MangaDex 返回了 ' + res.status);
    const json = res.json();
    if (json.result === 'error') {
      const first = (json.errors && json.errors[0]) || {};
      throw new SourceError(first.detail || first.title || 'MangaDex 返回错误');
    }
    return json;
  }

  async listManga(params, page) {
    const offset = (page - 1) * PAGE_SIZE;
    if (offset >= MAX_RESULTS) return { comics: [], maxPage: Math.floor(MAX_RESULTS / PAGE_SIZE) };
    const merged = Object.assign(
      {
        limit: PAGE_SIZE,
        offset: offset,
        includes: ['cover_art', 'author'],
        contentRating: this.contentRatings,
        availableTranslatedLanguage: this.languages || undefined,
      },
      params,
    );
    const json = await this.api('/manga?' + query(merged));
    const total = Math.min(json.total || 0, MAX_RESULTS);
    return {
      comics: json.data.map((item) => this.toComic(item)),
      maxPage: Math.max(1, Math.ceil(total / PAGE_SIZE)),
    };
  }

  coverUrl(item) {
    const cover = relation(item, 'cover_art')[0];
    if (!cover || !cover.attributes || !cover.attributes.fileName) return undefined;
    const size = this.config.coverQuality === '512' ? '512' : '256';
    return COVERS + '/' + item.id + '/' + cover.attributes.fileName + '.' + size + '.jpg';
  }

  titles(attributes) {
    const alt = attributes.altTitles || [];
    const find = (lang) => {
      for (const entry of alt) if (entry[lang]) return entry[lang];
      return null;
    };
    const chinese = find('zh') || find('zh-hk') || find('zh-ro');
    const main = pickLocalized(attributes.title, ['en', 'ja-ro', 'ja', 'ko-ro']);
    const title = chinese || main || '(无标题)';
    const others = [];
    if (chinese && main) others.push(main);
    for (const entry of alt) {
      const lang = Object.keys(entry)[0];
      if (['ja', 'zh', 'zh-hk', 'en', 'ko'].indexOf(lang) >= 0 && others.indexOf(entry[lang]) < 0 && entry[lang] !== title) {
        others.push(entry[lang]);
      }
    }
    return { title: title, others: others };
  }

  tagNames(attributes) {
    return (attributes.tags || []).map((tag) => {
      const name = pickLocalized(tag.attributes && tag.attributes.name, ['en']) || '';
      return { group: tag.attributes && tag.attributes.group, name: TAG_NAMES[name] || name };
    });
  }

  description(attributes) {
    const text = pickLocalized(attributes.description, ['zh', 'zh-hk', 'en']);
    return text ? text.trim() : undefined;
  }

  toComic(item) {
    const attributes = item.attributes || {};
    const authors = relation(item, 'author')
      .map((rel) => rel.attributes && rel.attributes.name)
      .filter((name) => !!name);
    return new Comic({
      id: item.id,
      title: this.titles(attributes).title,
      subtitle: authors.length ? authors.join(' / ') : undefined,
      cover: this.coverUrl(item),
      tags: this.tagNames(attributes).slice(0, 6).map((tag) => tag.name),
      description: this.description(attributes),
      status: STATUS[attributes.status],
    });
  }

  toDetails(item) {
    const attributes = item.attributes || {};
    const names = (type) => relation(item, type)
      .map((rel) => rel.attributes && rel.attributes.name)
      .filter((name) => !!name);
    const authors = names('author');
    for (const artist of names('artist')) if (authors.indexOf(artist) < 0) authors.push(artist);

    const tags = {};
    for (const tag of this.tagNames(attributes)) {
      const group = TAG_GROUPS[tag.group] || '其他';
      (tags[group] = tags[group] || []).push(tag.name);
    }
    const demographic = { shounen: '少年', shoujo: '少女', seinen: '青年', josei: '女性' }[attributes.publicationDemographic];
    if (demographic) (tags['受众'] = tags['受众'] || []).push(demographic);

    const info = [];
    if (attributes.year) info.push({ key: '年份', value: String(attributes.year) });
    if (attributes.originalLanguage) {
      info.push({ key: '原作语言', value: LANGUAGE_NAMES[attributes.originalLanguage] || attributes.originalLanguage });
    }
    if (attributes.lastChapter) info.push({ key: '最终话', value: String(attributes.lastChapter) });

    const titles = this.titles(attributes);
    return {
      title: titles.title,
      altTitles: titles.others,
      cover: this.coverUrl(item),
      description: this.description(attributes),
      authors: authors,
      tags: tags,
      status: STATUS[attributes.status] || 'unknown',
      url: 'https://mangadex.org/title/' + item.id,
      updatedAt: attributes.updatedAt,
      info: info,
    };
  }

  async loadChapters(mangaId) {
    const chapters = [];
    let offset = 0;
    // 防御：最多翻 40 页（2 万话），避免接口异常时无限循环。
    for (let round = 0; round < 40; round++) {
      const json = await this.api('/manga/' + encodeURIComponent(mangaId) + '/feed?' + query({
        limit: FEED_LIMIT,
        offset: offset,
        translatedLanguage: this.languages || undefined,
        includes: ['scanlation_group'],
        'order[volume]': 'asc',
        'order[chapter]': 'asc',
        contentRating: ['safe', 'suggestive', 'erotica', 'pornographic'],
      }));
      for (const item of json.data) {
        const chapter = this.toChapter(item);
        if (chapter) chapters.push(chapter);
      }
      offset += json.data.length;
      if (json.data.length === 0 || offset >= (json.total || 0)) break;
    }
    return chapters;
  }

  toChapter(item) {
    const a = item.attributes || {};
    if (a.isUnavailable) return null;
    const number = a.chapter !== null && a.chapter !== undefined && a.chapter !== '' ? Number(a.chapter) : null;
    let title = number === null || isNaN(number) ? '单篇' : '第 ' + a.chapter + ' 话';
    if (a.title) title += ' ' + a.title;
    const groups = relation(item, 'scanlation_group')
      .map((rel) => rel.attributes && rel.attributes.name)
      .filter((name) => !!name);
    return new Chapter({
      id: item.id,
      title: title,
      volume: a.volume ? '第 ' + a.volume + ' 卷' : undefined,
      number: number === null || isNaN(number) ? undefined : number,
      scanlator: groups.length ? groups.join(' & ') : undefined,
      language: a.translatedLanguage,
      publishedAt: a.publishAt || a.readableAt,
      pageCount: a.pages,
      externalUrl: a.externalUrl || undefined,
    });
  }

  /** 取章节的图片服务器。[useCache] 为 true 时同一章 10 分钟内复用上一次的结果。 */
  async atHome(chapterId, useCache) {
    this.atHomeCache = this.atHomeCache || {};
    const cached = this.atHomeCache[chapterId];
    if (useCache && cached && Date.now() - cached.fetchedAt < AT_HOME_TTL_MS) return cached;
    const json = await this.api('/at-home/server/' + encodeURIComponent(chapterId));
    const saver = this.config.dataSaver === true;
    const files = saver ? json.chapter.dataSaver : json.chapter.data;
    if (!files || files.length === 0) {
      throw SourceError.parse('这一话在 MangaDex 上没有图片，可能只能在官方站点阅读');
    }
    const server = {
      baseUrl: json.baseUrl,
      hash: json.chapter.hash,
      mode: saver ? 'data-saver' : 'data',
      files: files,
      fetchedAt: Date.now(),
    };
    this.atHomeCache[chapterId] = server;
    return server;
  }
}

registerSource(MangaDex);
