// Komga 内置源的测试。返回值按 Komga 1.x 的接口文档构造。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const script = fs.readFileSync(new URL('../../assets/sources/komga/main.js', import.meta.url), 'utf8');

const json = (value, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body: JSON.stringify(value) });

const SERVER = 'http://nas.local:25600';
// base64("me@example.com:p@ss 中")
const AUTH = Buffer.from('me@example.com:p@ss 中', 'utf8').toString('base64');
const account = { server: SERVER, auth: AUTH, username: 'me@example.com' };

const series = {
  id: 'S1',
  name: 'folder-name',
  booksCount: 2,
  lastModified: '2026-11-30T08:00:00Z',
  metadata: {
    title: '海边的图书馆',
    status: 'ONGOING',
    summary: '简介',
    publisher: '某出版社',
    language: 'zh',
    genres: ['奇幻'],
    tags: ['治愈'],
    alternateTitles: [{ label: 'ja', title: '海辺の図書館' }, { label: 'x', title: '海边的图书馆' }],
  },
  booksMetadata: {
    authors: [{ name: '作者甲', role: 'writer' }, { name: '作者甲', role: 'penciller' }, { name: '作者乙', role: 'colorist' }],
    tags: ['治愈', '日常'],
    releaseDate: '2024-01-01',
  },
};

const books = {
  content: [
    { id: 'B1', name: 'Vol.01', created: '2026-01-01T00:00:00Z', metadata: { title: '第 1 卷', number: '1', numberSort: 1, releaseDate: '2024-01-01' }, media: { pagesCount: 3 } },
    { id: 'B2', name: 'Vol.02', metadata: { title: '', number: '1.5', numberSort: 1.5 }, media: { pagesCount: 2 } },
  ],
  totalPages: 1,
};

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.pathname)) return typeof reply === 'function' ? reply(url, request) : reply;
    }
    return json({ error: 'no route' }, 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：探索页、搜索排序和登录字段', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '新加入', '全部']);
  assert.deepEqual(spec.login.loginWithCookies.fields, ['server', 'email', 'password']);
  assert.equal(spec.login.loginWithCookies.hasValidate, true);
});

test('没登录时要求先登录', async () => {
  const { runtime, seen } = setup();
  await assert.rejects(runtime.invoke('explore.0.load', [1]), (error) => {
    assert.match(error.message, /填写 Komga 服务器地址/);
    assert.equal(error.kind, 'loginRequired');
    return true;
  });
  assert.equal(seen.length, 0);
});

test('登录：补全地址，用 Basic 验证账号，登记图片请求头', async () => {
  const { runtime, seen, host } = setup({ '^/api/v2/users/me$': json({ id: 'u', email: 'me@example.com', roles: ['ADMIN'] }) });
  const result = await runtime.invoke('login.loginWithCookies.validate', [
    { server: ' nas.local:25600/ ', email: 'me@example.com', password: 'p@ss 中' },
  ]);
  assert.equal(seen[0].url, SERVER + '/api/v2/users/me');
  assert.equal(seen[0].headers.Authorization, 'Basic ' + AUTH);
  assert.deepEqual(result, account);
  assert.deepEqual(host.imageHeaders.get(SERVER), { Authorization: 'Basic ' + AUTH });
});

test('登录：旧版本退回 v1 接口；密码错误和不是 Komga 时给出提示', async () => {
  const ok = setup({
    '^/api/v2/users/me$': json({}, 404),
    '^/api/v1/users/me$': json({ email: 'me@example.com' }),
  });
  const result = await ok.runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, email: 'me@example.com', password: 'x' }]);
  assert.equal(result.username, 'me@example.com');

  const wrong = setup({ '^/api/v2/users/me$': json({}, 401) });
  await assert.rejects(
    wrong.runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, email: 'a', password: 'b' }]),
    /邮箱或密码不对/,
  );

  const html = setup({ '^/api/v2/users/me$': { status: 200, headers: {}, body: '<html></html>' } });
  await assert.rejects(
    html.runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, email: 'a', password: 'b' }]),
    /不是 Komga 服务器/,
  );

  const empty = setup();
  await assert.rejects(empty.runtime.invoke('login.loginWithCookies.validate', [{ server: '', email: 'a', password: 'b' }]), /服务器地址/);
});

test('列表：页码从 0 开始，带鉴权头，封面指向系列缩略图', async () => {
  const { runtime, seen, host } = setup({ '^/api/v1/series/updated$': json({ content: [series], totalPages: 7 }) });
  const page = await runtime.invoke('explore.0.load', [3], { account });
  const url = new URL(seen[0].url);
  assert.equal(url.searchParams.get('page'), '2');
  assert.equal(url.searchParams.get('size'), '20');
  assert.equal(seen[0].headers.Authorization, 'Basic ' + AUTH);
  assert.equal(page.maxPage, 7);
  const comic = page.comics[0];
  assert.equal(comic.id, 'S1');
  assert.equal(comic.title, '海边的图书馆');
  assert.equal(comic.cover, SERVER + '/api/v1/series/S1/thumbnail');
  assert.equal(comic.subtitle, '作者甲 / 作者乙');
  assert.equal(comic.status, 'ongoing');
  assert.ok(host.imageHeaders.has(SERVER), '第一次请求时登记图片请求头');
});

test('搜索：关键词和排序；空关键词时不带 search', async () => {
  const { runtime, seen } = setup({ '^/api/v1/series$': json({ content: [], totalPages: 0 }) });
  await runtime.invoke('search.load', [' 图书馆 ', ['lastModified,desc'], 1], { account });
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('search'), '图书馆');
  assert.equal(params.get('sort'), 'lastModified,desc');
  const page = await runtime.invoke('search.load', ['', [], 1], { account });
  assert.equal(new URL(seen[1].url).searchParams.has('search'), false);
  assert.equal(page.maxPage, 1);
});

test('详情：书按序号排成章节，作者去重，标签合并', async () => {
  const { runtime, seen } = setup({
    '^/api/v1/series/S1$': json(series),
    '^/api/v1/series/S1/books$': json(books),
  });
  const details = await runtime.invoke('comic.loadInfo', ['S1'], { account });
  const booksUrl = new URL(seen[1].url);
  assert.equal(booksUrl.searchParams.get('unpaged'), 'true');
  assert.equal(booksUrl.searchParams.get('sort'), 'metadata.numberSort,asc');
  assert.deepEqual(details.altTitles, ['海辺の図書館']);
  assert.deepEqual(details.authors, ['作者甲', '作者乙']);
  assert.deepEqual(details.tags, { '类型': ['奇幻'], '标签': ['治愈', '日常'] });
  assert.equal(details.status, 'ongoing');
  assert.equal(details.url, SERVER + '/series/S1');
  assert.deepEqual(details.chapters.map((c) => [c.id, c.title, c.number, c.pageCount]), [
    ['B1', '第 1 卷', 1, 3],
    ['B2', 'Vol.02', 1.5, 2],
  ]);
});

test('图片：页码从 1 开始，不认识的格式让服务器转 PNG，带鉴权头', async () => {
  const { runtime } = setup({
    '^/api/v1/books/B1/pages$': json([
      { number: 1, mediaType: 'image/jpeg' },
      { number: 2, mediaType: 'image/jxl' },
      { number: 3, mediaType: 'image/webp' },
    ]),
    '^/api/v1/books/EPUB/pages$': json([]),
  });
  const pages = await runtime.invoke('comic.loadPages', ['S1', 'B1'], { account });
  assert.deepEqual(pages.map((page) => page.url), [
    SERVER + '/api/v1/books/B1/pages/1',
    SERVER + '/api/v1/books/B1/pages/2?convert=png',
    SERVER + '/api/v1/books/B1/pages/3',
  ]);
  assert.deepEqual(pages[0].headers, { Authorization: 'Basic ' + AUTH });
  await assert.rejects(runtime.invoke('comic.loadPages', ['S1', 'EPUB'], { account }), /EPUB/);
});

test('密码失效时要求重新登录', async () => {
  const { runtime } = setup({ '^/api/v1/series/new$': json({}, 401) });
  await assert.rejects(runtime.invoke('explore.1.load', [1], { account }), (error) => {
    assert.equal(error.kind, 'loginRequired');
    return true;
  });
});
