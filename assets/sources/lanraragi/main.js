/*
 * LANraragi 内容源（Hako 内置）
 *
 * 连接用户自己搭的 LANraragi 服务器。在源设置里“登录”：填服务器地址和 API Key（服务器没设可留空）。
 * 一个档案就是一部漫画，只有一话。
 * - 服务器信息：GET /api/info（含每页条数 archives_per_page）
 * - 列表和搜索：GET /api/search?filter=&sortby=&order=&start=&newonly=
 * - 随机：GET /api/search/random?count=
 * - 详情：GET /api/archives/{id}/metadata
 * - 图片：GET /api/archives/{id}/files，返回每一页的地址
 * - 缩略图：GET /api/archives/{id}/thumbnail
 * 鉴权：Authorization: Bearer base64(API Key)。封面和图片的请求头通过 setImageHeaders 交给宿主。
 */

const DEFAULT_PAGE_SIZE = 100;
const RANDOM_COUNT = 30;

// 不显示在标签里的命名空间：前两个是元数据，后两个单独展示。
const HIDDEN_NAMESPACES = ['date_added', 'timestamp', 'source', 'artist'];
const NAMESPACE_NAMES = {
  artist: '作者', group: '社团', parody: '原作', series: '系列', character: '角色',
  language: '语言', category: '类别', event: '展会', female: '女性', male: '男性', other: '其他',
};

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function base64(text) {
  const bytes = [];
  const utf8 = unescape(encodeURIComponent(text));
  for (let i = 0; i < utf8.length; i++) bytes.push(utf8.charCodeAt(i));
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const n = (bytes[i] << 16) | ((bytes[i + 1] || 0) << 8) | (bytes[i + 2] || 0);
    out += B64[(n >> 18) & 63] + B64[(n >> 12) & 63];
    out += i + 1 < bytes.length ? B64[(n >> 6) & 63] : '=';
    out += i + 2 < bytes.length ? B64[n & 63] : '=';
  }
  return out;
}

/** 用户可能填 `nas:3000`、`http://nas:3000/`，统一成不带结尾斜杠的完整地址。 */
function normalizeServer(text) {
  let value = String(text || '').trim();
  if (!value) return '';
  if (!/^https?:\/\//i.test(value)) value = 'http://' + value;
  return value.replace(/\/+$/, '');
}

/** `artist:a, parody:b, tag` → [{ ns: 'artist', value: 'a' }, ...] */
function parseTags(text) {
  return String(text || '')
    .split(',')
    .map((item) => item.trim())
    .filter((item) => !!item)
    .map((item) => {
      const colon = item.indexOf(':');
      return colon > 0
        ? { ns: item.slice(0, colon).trim().toLowerCase(), value: item.slice(colon + 1).trim() }
        : { ns: '', value: item };
    });
}

function tagValues(tags, ns) {
  return tags.filter((tag) => tag.ns === ns).map((tag) => tag.value);
}

class Lanraragi extends Source {
  explore = [
    { title: '最近加入', load: (page) => this.list({ sortby: 'date_added', order: 'desc' }, page) },
    { title: '未读', load: (page) => this.list({ sortby: 'date_added', order: 'desc', newonly: 'true' }, page) },
    { title: '按标题', load: (page) => this.list({ sortby: 'title', order: 'asc' }, page) },
    { title: '随便看看', load: (page) => this.random(page) },
  ];

  search = {
    optionList: [
      {
        type: 'select',
        label: '排序',
        options: ['date_added:desc-最近加入', 'date_added:asc-最早加入', 'title:asc-标题 A→Z', 'title:desc-标题 Z→A'],
        default: 'date_added:desc',
      },
    ],
    load: (keyword, options, page) => {
      const sort = String((options && options[0]) || 'date_added:desc').split(':');
      return this.list({ filter: (keyword || '').trim(), sortby: sort[0], order: sort[1] || 'desc' }, page);
    },
  };

  comic = {
    loadInfo: async (id) => {
      const meta = await this.api('/api/archives/' + encodeURIComponent(id) + '/metadata');
      if (!meta || !meta.arcid) throw SourceError.parse('服务器上找不到这个档案');
      const tags = parseTags(meta.tags);
      const groups = {};
      for (const tag of tags) {
        if (HIDDEN_NAMESPACES.indexOf(tag.ns) >= 0) continue;
        const name = tag.ns ? NAMESPACE_NAMES[tag.ns] || tag.ns : '标签';
        (groups[name] = groups[name] || []).push(tag.value);
      }
      const info = [];
      if (meta.pagecount) info.push({ key: '页数', value: String(meta.pagecount) });
      if (meta.filename) info.push({ key: '文件', value: String(meta.filename) });
      const added = tagValues(tags, 'date_added')[0];
      const title = meta.title || meta.filename || meta.arcid;
      return new ComicDetails({
        title: title,
        cover: this.thumbnail(meta.arcid),
        description: meta.summary ? String(meta.summary).trim() : undefined,
        authors: tagValues(tags, 'artist'),
        tags: groups,
        status: 'completed',
        url: this.server + '/reader?id=' + encodeURIComponent(meta.arcid),
        updatedAt: added ? Number(added) : undefined,
        info: info,
        chapters: [new Chapter({ id: meta.arcid, title: '全 ' + (meta.pagecount || '?') + ' 页', pageCount: meta.pagecount || undefined })],
      });
    },

    loadPages: async (comicId) => {
      const data = await this.api('/api/archives/' + encodeURIComponent(comicId) + '/files?force=false');
      const pages = (data && data.pages) || [];
      if (pages.length === 0) throw SourceError.parse('这个档案里没有图片');
      const headers = this.authHeaders;
      return pages.map((path, index) => new Page({ index: index, url: this.absolute(path), headers: headers }));
    },
  };

  login = {
    loginWithCookies: {
      fields: ['server', 'apiKey'],
      validate: async (fields) => {
        const server = normalizeServer(fields.server);
        if (!server) throw new SourceError('请填写服务器地址，例如 http://192.168.1.10:3000');
        const apiKey = String(fields.apiKey || '').trim();
        const headers = apiKey ? { Authorization: 'Bearer ' + base64(apiKey) } : {};
        const res = await Network.get(server + '/api/info', headers);
        if (res.status === 401) throw new SourceError('API Key 不对');
        if (!res.ok) throw SourceError.network('服务器返回了 ' + res.status + '，请检查地址');
        let info;
        try {
          info = res.json();
        } catch (error) {
          throw SourceError.parse('这个地址不是 LANraragi 服务器');
        }
        if (!info || (info.version === undefined && info.name === undefined)) {
          throw SourceError.parse('这个地址不是 LANraragi 服务器');
        }
        // 无密码模式之外，只有写操作要 API Key；用搜索接口再确认一次 Key 能用。
        const check = await Network.get(server + '/api/search?start=0', headers);
        if (check.status === 401) throw new SourceError('API Key 不对');
        await this.setImageHeaders(server, headers);
        return {
          server: server,
          apiKey: apiKey,
          name: info.name || 'LANraragi',
          pageSize: Number(info.archives_per_page) || DEFAULT_PAGE_SIZE,
        };
      },
    },
  };

  // ─────────────── 内部方法 ───────────────

  get server() {
    const account = this.account;
    if (!account || !account.server) {
      throw SourceError.loginRequired('请先在源设置里填写 LANraragi 服务器地址');
    }
    return account.server;
  }

  get authHeaders() {
    const key = this.account && this.account.apiKey;
    return key ? { Authorization: 'Bearer ' + base64(key) } : {};
  }

  get pageSize() {
    return (this.account && Number(this.account.pageSize)) || DEFAULT_PAGE_SIZE;
  }

  absolute(path) {
    const text = String(path || '');
    if (/^https?:\/\//i.test(text)) return text;
    // 旧版本返回 ./api/...，新版本返回 /api/...
    return this.server + '/' + text.replace(/^\.?\/+/, '');
  }

  thumbnail(id) {
    return this.server + '/api/archives/' + encodeURIComponent(id) + '/thumbnail';
  }

  async api(path) {
    const server = this.server;
    // 封面由宿主直接下载，图片请求头每次启动登记一次，以防丢失。
    if (!this.imageHeadersReady) {
      await this.setImageHeaders(server, this.authHeaders);
      this.imageHeadersReady = true;
    }
    const res = await Network.get(server + path, this.authHeaders);
    if (res.status === 401) throw SourceError.loginRequired('API Key 不对或已失效，请重新登录');
    if (res.status === 404) throw SourceError.parse('服务器上找不到这个档案');
    if (!res.ok) throw SourceError.network('LANraragi 返回了 ' + res.status);
    try {
      return res.json();
    } catch (error) {
      throw SourceError.parse('LANraragi 返回的不是 JSON');
    }
  }

  async list(params, page) {
    const size = this.pageSize;
    const query = Object.assign({ filter: '', start: (page - 1) * size }, params);
    const text = Object.keys(query)
      .map((key) => encodeURIComponent(key) + '=' + encodeURIComponent(String(query[key])))
      .join('&');
    const data = await this.api('/api/search?' + text);
    const list = (data && data.data) || [];
    const total = typeof data.recordsFiltered === 'number' ? data.recordsFiltered : (page - 1) * size + list.length;
    return {
      comics: list.map((item) => this.toComic(item)),
      maxPage: Math.max(1, Math.ceil(total / size)),
    };
  }

  async random(page) {
    if (page > 1) return { comics: [], maxPage: 1 };
    const data = await this.api('/api/search/random?count=' + RANDOM_COUNT);
    return { comics: ((data && data.data) || []).map((item) => this.toComic(item)), maxPage: 1 };
  }

  toComic(item) {
    const tags = parseTags(item.tags);
    const artists = tagValues(tags, 'artist');
    return new Comic({
      id: item.arcid,
      title: item.title || item.filename || item.arcid,
      subtitle: artists.length ? artists.join(' / ') : undefined,
      cover: this.thumbnail(item.arcid),
      tags: tags.filter((tag) => HIDDEN_NAMESPACES.indexOf(tag.ns) < 0).map((tag) => tag.value).slice(0, 6),
      description: item.pagecount ? item.pagecount + ' 页' : undefined,
      status: 'completed',
    });
  }
}

registerSource(Lanraragi);
