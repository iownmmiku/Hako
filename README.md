# MangaFlow

一款自由的漫画阅读器（Android，Flutter 实现）。交互与架构上参考了
[Venera](https://github.com/venera-app/venera) 和
[Mihon](https://github.com/mihonapp/mihon)，从零实现。

## 当前进度

- [x] P0 脚手架与 Android 构建打通
- [x] P1 基础设施：数据库、设置、网络（代理 / 限速 / 按源隔离的 Cookie）、日志、主题、主页签、图片缓存
- [ ] P2 内容源插件系统 + 内置源（MangaDex、Bangumi）
- [ ] P3 探索 / 搜索 / 详情
- [ ] P4 阅读器
- [ ] P5 书架与动态
- [ ] P6 追踪（Bangumi）
- [ ] P7 下载与离线
- [ ] P8 收尾与正式包

## 构建

**工程必须放在纯 ASCII 路径下**（例如 `D:\MangaFlow`）。Flutter 的 release
构建用 `gen_snapshot` 做 AOT 编译，它读不了含中文的路径。

```bat
tool\check.cmd       :: 静态分析 + 全部测试，并生成 build\screenshots\ 下的页面截图
tool\build_apk.cmd   :: 构建 release APK 并复制到 dist\
```

- JDK：`flutter config --jdk-dir D:\jdk-21`（PATH 上默认的 JDK 25 不行）
- `flutter` 命令一律带 `--no-version-check`，否则会去 GitHub 做版本检查并卡住
- Gradle 与 Maven 依赖已配置国内镜像（腾讯 / 阿里云），官方源作兜底
- `sqlite3` 包的构建钩子要从 GitHub 下载预编译的 SQLite 库，且自身没有超时，
  直连挂住时整个构建会一直停着。两个脚本会先调用 `tool\fetch_sqlite_prebuilt.mjs`
  用带超时和重试的 curl 下好并校验（下载一次后命中缓存，不再联网）；开着代理时
  它会自动走 `HTTPS_PROXY`
- 插件的源码在 C 盘的 pub 缓存里、工程在 D 盘时，Kotlin 增量编译会因跨盘符报
  “Could not close incremental caches”，所以 `gradle.properties` 里关掉了它
- 发布签名在 `android\keystore\mangaflow-release.jks`，口令在
  `android\key.properties`。这两个文件不入库，**请自行备份**，丢了就无法再
  用同一签名覆盖安装升级

## 目录

```
lib/app        入口、路由、主题、Riverpod 提供者
lib/core       基础设施：日志、路径、设置、数据库、网络、图片
lib/features   各功能页面
lib/source     内容源插件系统（P2 起）
test           单元测试与截图测试
tool           构建脚本
```
