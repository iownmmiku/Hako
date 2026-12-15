// LANraragi 内置源的测试。返回值按 LANraragi 0.9 的接口文档构造。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const script = fs.readFileSync(new URL('../../assets/sources/lanraragi/main.js', import.meta.url), 'utf8');

const json = (value, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body: JSON.stringify(value) });

const SERVER = 'http://nas:3000';
const KEY = 'secret-key';
const BEARER = 'Bearer ' + Buffer.from(KEY).toString('base64');
const account = { server: SERVER, apiKey: KEY, name: 'My Library', pageSize: 50 };

const archive = {
  arcid: 'abc123',
  title: '旅行手记',
  tags: 'artist:画师甲, artist:画师乙, parody:原作, date_added:1700000000, source:example.org, 风景, language:中文',
  pagecount: 24,
  extension: 'zip',
  isnew: 'true',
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
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近加入', '未读', '按标题', '随便看看']);
  assert.deepEqual(spec.login.loginWithCookies.fields, ['server', 'apiKey']);
});

test('没登录时要求先填服务器', async () => {
  const { runtime } = setup();
  await assert.rejects(runtime.invoke('explore.0.load', [1]), (error) => {
    assert.equal(error.kind, 'loginRequired');
    return true;
  });
});

test('登录：补全地址，校验 Key，记下每页条数并登记图片请求头', async () => {
  const { runtime, seen, host } = setup({
    '^/api/info$': json({ name: 'My Library', version: '0.9.21', archives_per_page: 50, nofun_mode: true }),
    '^/api/search$': json({ data: [], recordsFiltered: 0, recordsTotal: 0 }),
  });
  const result = await runtime.invoke('login.loginWithCookies.validate', [{ server: 'nas:3000/', apiKey: KEY }]);
  assert.equal(seen[0].url, SERVER + '/api/info');
  assert.equal(seen[0].headers.Authorization, BEARER);
  assert.deepEqual(result, account);
  assert.deepEqual(host.imageHeaders.get(SERVER), { Authorization: BEARER });
});

test('登录：Key 不对、不是 LANraragi、没填地址', async () => {
  const wrong = setup({ '^/api/info$': json({ name: 'x', version: '1' }), '^/api/search$': json({}, 401) });
  await assert.rejects(wrong.runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, apiKey: 'bad' }]), /API Key 不对/);

  const other = setup({ '^/api/info$': json({ hello: 'world' }) });
  await assert.rejects(other.runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, apiKey: '' }]), /不是 LANraragi/);

  const empty = setup();
  await assert.rejects(empty.runtime.invoke('login.loginWithCookies.validate', [{ server: ' ', apiKey: '' }]), /服务器地址/);
});

test('不填 Key 时不带鉴权头', async () => {
  const { runtime, seen } = setup({
    '^/api/info$': json({ name: 'Open', version: '0.9.21', archives_per_page: 100 }),
    '^/api/search$': json({ data: [] }),
  });
  const result = await runtime.invoke('login.loginWithCookies.validate', [{ server: SERVER, apiKey: '' }]);
  assert.equal(seen[0].headers.Authorization, undefined);
  assert.equal(result.pageSize, 100);
});

test('列表：按服务器的每页条数算偏移和页数，标签去掉元数据', async () => {
  const { runtime, seen } = setup({ '^/api/search$': json({ data: [archive], recordsFiltered: 120, recordsTotal: 300 }) });
  const page = await runtime.invoke('explore.1.load', [3], { account });
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('start'), '100');
  assert.equal(params.get('sortby'), 'date_added');
  assert.equal(params.get('order'), 'desc');
  assert.equal(params.get('newonly'), 'true');
  assert.equal(seen[0].headers.Authorization, BEARER);
  assert.equal(page.maxPage, 3); // 120 / 50
  const comic = page.comics[0];
  assert.equal(comic.id, 'abc123');
  assert.equal(comic.cover, SERVER + '/api/archives/abc123/thumbnail');
  assert.equal(comic.subtitle, '画师甲 / 画师乙');
  assert.deepEqual(comic.tags, ['原作', '风景', '中文']);
  assert.equal(comic.description, '24 页');
});

test('搜索：关键词原样交给服务器，排序拆成字段和方向', async () => {
  const { runtime, seen } = setup({ '^/api/search$': json({ data: [], recordsFiltered: 0 }) });
  await runtime.invoke('search.load', [' artist:画师甲 ', ['title:desc'], 1], { account });
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('filter'), 'artist:画师甲');
  assert.equal(params.get('sortby'), 'title');
  assert.equal(params.get('order'), 'desc');
  assert.equal(params.get('start'), '0');
});

test('随便看看：只有一页', async () => {
  const { runtime, seen } = setup({ '^/api/search/random$': json({ data: [archive] }) });
  const page = await runtime.invoke('explore.3.load', [1], { account });
  assert.equal(new URL(seen[0].url).searchParams.get('count'), '30');
  assert.equal(page.comics.length, 1);
  assert.deepEqual((await runtime.invoke('explore.3.load', [2], { account })).comics, []);
});

test('详情：一个档案一话，标签按命名空间分组', async () => {
  const { runtime } = setup({ '^/api/archives/abc123/metadata$': json(Object.assign({ summary: ' 简介 ', filename: 'trip.zip' }, archive)) });
  const details = await runtime.invoke('comic.loadInfo', ['abc123'], { account });
  assert.equal(details.title, '旅行手记');
  assert.deepEqual(details.authors, ['画师甲', '画师乙']);
  assert.deepEqual(details.tags, { '原作': ['原作'], '标签': ['风景'], '语言': ['中文'] });
  assert.equal(details.description, '简介');
  assert.equal(details.updatedAt, 1700000000);
  assert.equal(details.url, SERVER + '/reader?id=abc123');
  assert.deepEqual(details.chapters, [{ id: 'abc123', title: '全 24 页', pageCount: 24 }]);
});

test('图片：新旧两种相对路径都补成完整地址，带鉴权头', async () => {
  const { runtime } = setup({
    '^/api/archives/abc123/files$': json({
      job: 0,
      pages: ['/api/archives/abc123/page?path=001.jpg', './api/archives/abc123/page?path=002.jpg', 'http://cdn/003.jpg'],
    }),
  });
  const pages = await runtime.invoke('comic.loadPages', ['abc123', 'abc123'], { account });
  assert.deepEqual(pages.map((page) => page.url), [
    SERVER + '/api/archives/abc123/page?path=001.jpg',
    SERVER + '/api/archives/abc123/page?path=002.jpg',
    'http://cdn/003.jpg',
  ]);
  assert.deepEqual(pages[1].headers, { Authorization: BEARER });
});
