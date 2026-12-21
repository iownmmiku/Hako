# Hako · 次元匣内容源开发指南

应用内置 QuickJS 和 `assets/source_sdk/prelude.js`。每个源提供一个声明文件和一段脚本。把下面两份文件直接放在 ZIP 根目录，通过「我的 → 内容源」安装。脚本在结尾调用一次 `registerSource`。

## 最小示例

### manifest.json

```json
{
  "id": "demo.books",
  "name": "示例书店",
  "version": "1.0.0",
  "minAppVersion": "0.1.0",
  "capabilities": ["explore", "search", "read"],
  "lang": "zh",
  "rateLimit": 2
}
```

`id`、`name`、`version` 必填。ID 长度为 1 至 64 个字符，以小写字母或数字开头，其余字符还可以使用点、下划线和短横线。更新时保留 ID，递增版本号。外部源不能覆盖内置源。可选字段还有 `description`、`author`、`website`、`userAgent`、`nsfw` 和 `enabledByDefault`。标记为成人内容的源默认停用；要先填服务器地址才能用的源可以把 `enabledByDefault` 设成 `false`，首次安装时停用。`userAgent` 同时用于封面和阅读图片的下载。

### main.js

此示例可离线查看列表和详情。阅读前请将图片地址替换为你有权提供的 HTTPS 图片。

```js
class Demo extends Source {
  book = new Comic({ id: 'a', title: '纸上旅行' });

  explore = [{
    title: '推荐',
    load: async page => ({ comics: page === 1 ? [this.book] : [], maxPage: 1 })
  }];

  search = {
    load: async (keyword, options, page) =>
      page === 1 && this.book.title.includes(keyword) ? [this.book] : []
  };

  comic = {
    loadInfo: async id => new ComicDetails({
      id, title: this.book.title,
      chapters: [new Chapter({ id: 'ch1', title: '第一话', number: 1 })]
    }),
    loadPages: async (comicId, chapterId) => [
      new Page({ index: 0, url: 'https://example.org/page1.jpg' })
    ]
  };
}
registerSource(Demo);
```

## 调用约定

Hako 保持 SDK v1 的调用方式。脚本仍用 `registerSource` 注册，`this.app` 仍提供版本、平台和语言。旧脚本使用的 `__mf` 和 `__mf_bridge` 分别是 `__hako` 和 `__hako_bridge` 的兼容别名。

列表页码从 1 开始，图片下标从 0 开始。列表可直接返回数组，表示只有一页。也可返回 `{comics, maxPage}`，省略总页数时用空列表表示结束。漫画和章节 ID 要保持稳定，书架、进度与下载都依赖它们。

| 方法 | 输入 | 返回值 |
| --- | --- | --- |
| `explore[i].load` | page | 漫画列表 |
| `search.load` | keyword, options, page | 漫画列表，options 按 optionList 顺序传值 |
| `categoryComics.load` | category, param, options, page | 漫画列表 |
| `categoryComics.ranking.load` | option, page | 排行列表 |
| `comic.loadInfo` | comicId | 含 id、title、chapters 的详情，可带 cover、authors、tags、description |
| `comic.loadPages` | comicId, chapterId | 图片地址数组，或含 url、index、headers、extra 的对象数组 |
| `comic.resolvePage` | comicId, chapterId, page | 可选，刷新到期地址后返回图片对象 |
| `tracking.search` | keyword | 含 id、title 的候选数组 |
| `tracking.pull` | remoteId | 远端状态，未收藏时返回 null |
| `tracking.push` | remoteId, state | 写入远端，失败时抛出异常 |

## 网络、配置与调试

用 `const res = await Network.get(url, headers)` 发请求。先检查 `res.ok` 和 `res.status`，成功后通过 `res.json()`、`res.text()` 或 `res.bytes()` 读取结果。失败时可抛出 `new SourceError('获取目录失败', 'network')`。

通过 `this.config` 读取设置，通过 `await this.saveData(key, value)` 和 `await this.loadData(key)` 保存和读取本源数据。不要将账号信息写入日志。

只能在官网看的章节（付费、提前看、App 限定）给 `Chapter` 加 `externalUrl`，应用会打开这个网址，不会调用 `loadPages`。

封面和阅读图片由应用直接下载，不经过脚本。图片需要鉴权时，调用 `await this.setImageHeaders(prefix, headers)`：地址以 `prefix` 开头的图片请求都会带上这些请求头，传空对象取消。退出登录时应用会清掉登记的请求头。`loadPages` 返回的图片也可以在每页的 `headers` 里单独带请求头。

可参考的内置源：`mangadex`（分页、图片地址刷新）、`zaimanhua`（分类、排行、带签名的图片）、`dongmanmanhua`（纯 HTML 解析、目录翻页、图片只取正文图）、`dm5`（固定电脑版 UA、图片带 cid/key 且要给这一话登记 Referer）、`kkk`（话页签名换图：先取 DM5_VIEWSIGN 再调 `chapterfun.ashx`，响应是 packer，源里自带解包）、`weebcentral`（HTML 列表、超长目录、取图接口分页）、`flamecomics`（JSON 作品表、`__NEXT_DATA__` 里的全量目录、JSON-LD 兜底）、`manwaba`（POST 列表、可改域名）、`kuaikan`（按字面量解析 `__NUXT__`，不执行网页脚本）、`mkzhan` 和 `kanman`（JSON 接口、付费章节用 `externalUrl` 指向官网）、`tapas`（按总数并行取目录）、`ganganonline`（`__NEXT_DATA__`、本地搜索）、`theduck`（多页合成一话，用 `resolvePage` 翻到才取图）、`komga` 和 `lanraragi`（自建服务器登录、图片鉴权）、`bangumi`（追踪）。它们都在 `assets/sources/` 下。

图片要鉴权时用 `this.setImageHeaders(prefix, headers)` 登记；`dm5` 就是靠它在每次 `loadPages` 里登记当话的 `Referer`，否则图片 CDN 返回 500。

在「我的 → 内容源调试台」选择已启用的源，依次调用 `explore.0.load`、`comic.loadInfo` 和 `comic.loadPages`，参数分别使用 `[1]`、`["a"]` 和 `["a","ch1"]`。在项目根目录运行 `node --test tool/sdk_tests/*.test.mjs` 验证 SDK 与示例。

源仓库的索引可使用 `{"sources":[{"id":"demo.books","name":"示例书店","version":"1.0.0","url":"demo.zip"}]}`。相对路径以索引地址为基准。建议附加 ZIP 的小写十六进制 `sha256`，应用会在安装前比对。

把内置源打成可安装的源包并生成索引：

```powershell
node tool/pack_sources.mjs                       # 全部内置源，输出到 repo/
node tool/pack_sources.mjs dongmanmanhua         # 只打一个，其余条目沿用原索引
node tool/pack_sources.mjs --out D:\my-repo      # 输出到别的目录
```

产物默认在 `repo/`：每个源一个 `<id>-<version>.zip`（根目录只有 `manifest.json` 和 `main.js`，和手动安装的包一致），外加 `index.json`（带上清单里的说明、作者、语言、`nsfw` 和 `minAppVersion`）。`repo/` 就是应用里的官方源仓库，推送到 GitHub 后经 jsDelivr 分发。

- 打包结果是确定的：zip 里的时间戳固定、文本统一成 LF，同样的源在哪台机器上打出来 sha256 都一样。
- 源的内容变了但版本号没升时脚本会报错退出，因为已经装了这个版本的用户收不到更新。确实要覆盖时加 `--force`。
- 打全部源时，会删掉索引里已经没有的旧版本 zip。

也可以把整个目录挂到任意静态服务器，在「我的 → 内容源 → 源仓库」填 `index.json` 的地址；单个 zip 可以直接发给别人安装。
