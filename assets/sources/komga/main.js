/*
 * Komga 内容源（Hako 内置）
 *
 * 连接用户自己搭的 Komga 服务器。在源设置里“登录”：填服务器地址、Komga 的邮箱和密码。
 * Komga 的“系列”对应一部漫画，系列里的每本书对应一话。
 * - 账号：GET /api/v2/users/me（旧版本是 /api/v1/users/me）
 * - 系列列表和搜索：GET /api/v1/series?search=&page=&size=&sort=
 * - 最近更新、新加入：GET /api/v1/series/updated、/api/v1/series/new
 * - 系列详情：GET /api/v1/series/{id}
 * - 系列里的书：GET /api/v1/series/{id}/books?unpaged=true&sort=metadata.numberSort,asc
 * - 书的页面：GET /api/v1/books/{id}/pages；图片 /api/v1/books/{id}/pages/{页码，从 1 开始}
 * 鉴权：HTTP Basic。封面和图片的请求头通过 setImageHeaders 交给宿主。
 */

const PAGE_SIZE = 20;
// Flutter 能直接解码的格式；其余（如 JPEG XL、AVIF）让 Komga 转成 PNG。
const DECODABLE = ['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/bmp'];
const STATUS = { ONGOING: 'ongoing', ENDED: 'completed', HIATUS: 'hiatus', ABANDONED: 'cancelled' };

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

/** 用户可能填 `nas:25600`、`http://nas:25600/`，统一成不带结尾斜杠的完整地址。 */
function normalizeServer(text) {
  let value = String(text || '').trim();
  if (!value) return '';
  if (!/^https?:\/\//i.test(value)) value = 'http://' + value;
  return value.replace(/\/+$/, '');
}

function unique(list) {
  const out = [];
  for (const item of list) if (item && out.indexOf(item) < 0) out.push(item);
  return out;
}

class Komga extends Source {
  explore = [
    { title: '最近更新', load: (page) => this.series('/api/v1/series/updated', {}, page) },
    { title: '新加入', load: (page) => this.series('/api/v1/series/new', {}, page) },
    { title: '全部', load: (page) => this.series('/api/v1/series', { sort: 'metadata.titleSort,asc' }, page) },
  ];

  search = {
    optionList: [
      {
        type: 'select',
        label: '排序',
        options: ['metadata.titleSort,asc-标题', 'lastModified,desc-最近更新', 'createdDate,desc-最近加入'],
        default: 'metadata.titleSort,asc',
      },
    ],
    load: (keyword, options, page) => this.series('/api/v1/series', {
      search: (keyword || '').trim() || undefined,
      sort: (options && options[0]) || 'metadata.titleSort,asc',
    }, page),
  };

  comic = {
    loadInfo: async (id) => {
      const series = await this.api('/api/v1/series/' + encodeURIComponent(id));
      const books = await this.api('/api/v1/series/' + encodeURIComponent(id) +
        '/books?unpaged=true&sort=metadata.numberSort,asc');
      const meta = series.metadata || {};
      const booksMeta = series.booksMetadata || {};
      const authors = unique((booksMeta.authors || []).map((author) => author && author.name));
      const tags = {};
      if (meta.genres && meta.genres.length) tags['类型'] = meta.genres;
      const plainTags = unique([].concat(meta.tags || [], booksMeta.tags || []));
      if (plainTags.length) tags['标签'] = plainTags;
      const info = [];
      if (meta.publisher) info.push({ key: '出版社', value: meta.publisher });
      if (meta.language) info.push({ key: '语言', value: meta.language });
      if (series.booksCount) info.push({ key: '册数', value: String(series.booksCount) });
      if (booksMeta.releaseDate) info.push({ key: '发行', value: booksMeta.releaseDate });
      const title = meta.title || series.name;
      return new ComicDetails({
        title: title,
        altTitles: unique((meta.alternateTitles || []).map((alt) => alt && alt.title)).filter((alt) => alt !== title),
        cover: this.server + '/api/v1/series/' + encodeURIComponent(series.id) + '/thumbnail',
        description: (meta.summary || booksMeta.summary || '').trim() || undefined,
        authors: authors,
        tags: tags,
        status: STATUS[meta.status] || 'unknown',
        url: this.server + '/series/' + encodeURIComponent(series.id),
        updatedAt: series.lastModified || undefined,
        info: info,
        chapters: ((books && books.content) || []).map((book) => this.toChapter(book)),
      });
    },

    loadPages: async (comicId, chapterId) => {
      const pages = await this.api('/api/v1/books/' + encodeURIComponent(chapterId) + '/pages');
      if (!Array.isArray(pages) || pages.length === 0) {
        throw SourceError.parse('这本书没有可显示的图片页，可能是 EPUB 文字书');
      }
      const headers = this.authHeaders;
      const base = this.server + '/api/v1/books/' + encodeURIComponent(chapterId) + '/pages/';
      return pages.map((page, index) => new Page({
        index: index,
        url: base + page.number + (DECODABLE.indexOf(page.mediaType) >= 0 ? '' : '?convert=png'),
        headers: headers,
      }));
    },
  };

  login = {
    loginWithCookies: {
      fields: ['server', 'email', 'password'],
      validate: async (fields) => {
        const server = normalizeServer(fields.server);
        if (!server) throw new SourceError('请填写服务器地址，例如 http://192.168.1.10:25600');
        const email = String(fields.email || '').trim();
        if (!email || !fields.password) throw new SourceError('请填写 Komga 的邮箱和密码');
        const auth = base64(email + ':' + fields.password);
        const headers = { Authorization: 'Basic ' + auth };
        let res = await Network.get(server + '/api/v2/users/me', headers);
        if (res.status === 404) res = await Network.get(server + '/api/v1/users/me', headers);
        if (res.status === 401) throw new SourceError('邮箱或密码不对');
        if (!res.ok) throw SourceError.network('服务器返回了 ' + res.status + '，请检查地址');
        let me;
        try {
          me = res.json();
        } catch (error) {
          throw SourceError.parse('这个地址不是 Komga 服务器');
        }
        if (!me || !me.email) throw SourceError.parse('这个地址不是 Komga 服务器');
        await this.setImageHeaders(server, headers);
        return { server: server, auth: auth, username: me.email };
      },
    },
  };

  // ─────────────── 内部方法 ───────────────

  get server() {
    const account = this.account;
    if (!account || !account.server || !account.auth) {
      throw SourceError.loginRequired('请先在源设置里填写 Komga 服务器地址和账号');
    }
    return account.server;
  }

  get authHeaders() {
    return { Authorization: 'Basic ' + this.account.auth };
  }

  async api(path) {
    const server = this.server;
    // 封面由宿主直接下载，图片请求头每次启动登记一次，以防丢失。
    if (!this.imageHeadersReady) {
      await this.setImageHeaders(server, this.authHeaders);
      this.imageHeadersReady = true;
    }
    const res = await Network.get(server + path, Object.assign({ Accept: 'application/json' }, this.authHeaders));
    if (res.status === 401) throw SourceError.loginRequired('Komga 账号或密码已失效，请重新登录');
    if (res.status === 404) throw SourceError.parse('服务器上找不到这个条目');
    if (!res.ok) throw SourceError.network('Komga 返回了 ' + res.status);
    try {
      return res.json();
    } catch (error) {
      throw SourceError.parse('Komga 返回的不是 JSON');
    }
  }

  async series(path, params, page) {
    const query = Object.assign({ page: page - 1, size: PAGE_SIZE }, params);
    const text = Object.keys(query)
      .filter((key) => query[key] !== undefined && query[key] !== '')
      .map((key) => encodeURIComponent(key) + '=' + encodeURIComponent(String(query[key])))
      .join('&');
    const data = await this.api(path + '?' + text);
    return {
      comics: ((data && data.content) || []).map((item) => this.toComic(item)),
      maxPage: Math.max(1, (data && data.totalPages) || 1),
    };
  }

  toComic(item) {
    const meta = item.metadata || {};
    const authors = unique(((item.booksMetadata && item.booksMetadata.authors) || []).map((author) => author && author.name));
    return new Comic({
      id: item.id,
      title: meta.title || item.name,
      subtitle: authors.length ? authors.slice(0, 3).join(' / ') : undefined,
      cover: this.server + '/api/v1/series/' + encodeURIComponent(item.id) + '/thumbnail',
      tags: (meta.genres || []).slice(0, 6),
      description: meta.summary || undefined,
      status: STATUS[meta.status],
    });
  }

  toChapter(book) {
    const meta = book.metadata || {};
    const number = typeof meta.numberSort === 'number' ? meta.numberSort : Number(meta.number);
    return new Chapter({
      id: book.id,
      title: meta.title || book.name,
      number: isNaN(number) ? undefined : number,
      publishedAt: meta.releaseDate || book.created || undefined,
      pageCount: (book.media && book.media.pagesCount) || undefined,
    });
  }
}

registerSource(Komga);
