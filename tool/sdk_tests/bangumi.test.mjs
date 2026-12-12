// Bangumi 内置源的测试。本机连不上 bgm.tv，样本按官方 OpenAPI 规格编写。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) =>
  fs.readFileSync(new URL('./fixtures/bangumi/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(
  new URL('../../assets/sources/bangumi/main.js', import.meta.url),
  'utf8',
);

const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });
const empty = (status) => ({ status, headers: {}, body: '' });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    const key = request.method + ' ' + url.pathname;
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(key)) return typeof reply === 'function' ? reply(request) : reply;
    }
    return json('{"title":"Not Found"}', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen };
}

const logged = { account: { token: 'tok123', username: 'reader' } };

test('describe：目录型源，带登录和追踪', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['热门', '排行', '新作']);
  assert.equal(spec.comic.loadInfo, true);
  assert.equal(spec.comic.loadPages, undefined);
  assert.deepEqual(spec.login.loginWithCookies.fields, ['token']);
  assert.deepEqual(spec.tracking.statuses.map((status) => status.text), ['想读', '在读', '读过', '搁置', '抛弃']);
  assert.equal(spec.tracking.hasPush, true);
});

test('热门：POST 搜索，只要书籍，默认排除 R18', async () => {
  const { runtime, seen } = setup({ '^POST /v0/search/subjects$': json(fixture('search.json')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  const request = seen[0];
  assert.match(request.url, /limit=20&offset=0$/);
  assert.deepEqual(JSON.parse(request.body), { keyword: '', sort: 'heat', filter: { type: [1], nsfw: false } });
  assert.equal(request.headers['content-type'], 'application/json');

  assert.equal(page.maxPage, 3);
  assert.deepEqual(page.comics[0], {
    id: '7157',
    title: '海贼王',
    subtitle: 'ONE PIECE',
    cover: 'https://lain.bgm.tv/pic/cover/c/a1/b2/7157_x.jpg',
    tags: ['漫画', '尾田荣一郎', '热血'],
    description: '海贼王哥尔·D·罗杰在临死前说出的一句话，让全世界的人们奔向大海。',
    score: 8.1,
  });
  // 没有中文名、没有封面、没有评分的条目也能正常映射。
  assert.deepEqual(page.comics[1], { id: '1234', title: 'スパイファミリー', tags: [] });
});

test('排行：GET 浏览漫画分类，第 2 页偏移 20', async () => {
  const { runtime, seen } = setup({ '^GET /v0/subjects$': json(fixture('browse.json')) });
  const page = await runtime.invoke('explore.1.load', [2]);
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('type'), '1');
  assert.equal(params.get('cat'), '1001');
  assert.equal(params.get('sort'), 'rank');
  assert.equal(params.get('offset'), '20');
  assert.equal(page.comics[0].title, '剑风传奇');
  assert.equal(page.maxPage, 1250);
});

test('打开 R18 设置后不再排除，登录后带上 Token', async () => {
  const { runtime, seen } = setup({ '^POST /v0/search/subjects$': json(fixture('search.json')) });
  await runtime.invoke('search.load', ['海贼', ['rank'], 1], { config: { showNsfw: true }, ...logged });
  const body = JSON.parse(seen[0].body);
  assert.deepEqual(body, { keyword: '海贼', sort: 'rank', filter: { type: [1] } });
  assert.equal(seen[0].headers.Authorization, 'Bearer tok123');
});

test('详情：不可阅读，信息框、作者、跨源搜索用的名字', async () => {
  const { runtime } = setup({ '^GET /v0/subjects/7157$': json(fixture('subject.json')) });
  const details = await runtime.invoke('comic.loadInfo', ['7157']);
  assert.equal(details.title, '海贼王');
  assert.equal(details.subtitle, 'ONE PIECE');
  assert.equal(details.readable, false);
  assert.deepEqual(details.chapters, []);
  assert.deepEqual(details.authors, ['尾田荣一郎']);
  assert.equal(details.score, 8.1);
  assert.equal(details.rank, 230);
  assert.deepEqual(details.extra.crossSearch, ['海贼王', 'ONE PIECE']);
  const info = Object.fromEntries(details.info.map((item) => [item.key, item.value]));
  assert.equal(info['出版社'], '日本：集英社、中国大陆：浙江人民美术出版社');
  assert.equal(info['话数'], '1130');
  assert.equal(info['收藏'], '10800 人');
  assert.equal(info['中文名'], undefined, '和标题重复的不再列出');
});

test('登录：Token 有效返回账号信息，无效返回 null', async () => {
  const { runtime, seen } = setup({
    '^GET /v0/me$': (request) =>
      request.headers.Authorization === 'Bearer good' ? json(fixture('me.json')) : empty(401),
  });
  const account = await runtime.invoke('login.loginWithCookies.validate', [{ token: ' good ' }]);
  assert.deepEqual(account, {
    token: 'good',
    username: 'reader',
    nickname: '读者',
    avatar: 'https://lain.bgm.tv/pic/user/l/icon.jpg',
  });
  assert.equal(await runtime.invoke('login.loginWithCookies.validate', [{ token: 'bad' }]), null);
  assert.equal(await runtime.invoke('login.loginWithCookies.validate', [{ token: '' }]), null);
  assert.equal(seen.length, 2);
});

test('追踪：未登录时要求登录', async () => {
  const { runtime } = setup();
  await assert.rejects(() => runtime.invoke('tracking.pull', ['7157']), (error) => error.kind === 'loginRequired');
});

test('追踪：拉取远端状态，没收藏过返回 null', async () => {
  const { runtime } = setup({
    '^GET /v0/users/-/collections/7157$': json(fixture('collection.json')),
    '^GET /v0/users/-/collections/9$': json('{"title":"Not Found"}', 404),
  });
  assert.deepEqual(await runtime.invoke('tracking.pull', ['7157'], logged), {
    status: 3,
    progress: 1050,
    volumes: 105,
    score: 9,
  });
  assert.equal(await runtime.invoke('tracking.pull', ['9'], logged), null);
});

test('追踪：推送状态、进度和评分，评分限制在 0–10', async () => {
  const { runtime, seen } = setup({ '^POST /v0/users/-/collections/7157$': empty(204) });
  assert.equal(await runtime.invoke('tracking.push', ['7157', { status: 3, progress: 12.7, score: 11 }], logged), true);
  assert.deepEqual(JSON.parse(seen[0].body), { type: 3, ep_status: 12, rate: 10 });
  assert.equal(seen[0].headers.Authorization, 'Bearer tok123');
});

test('Token 过期时报 loginRequired', async () => {
  const { runtime } = setup({ '^POST /v0/users/-/collections/7157$': empty(401) });
  await assert.rejects(
    () => runtime.invoke('tracking.push', ['7157', { status: 2 }], logged),
    (error) => error.kind === 'loginRequired' && /过期/.test(error.message),
  );
});

test('追踪搜索返回候选条目', async () => {
  const { runtime } = setup({ '^POST /v0/search/subjects$': json(fixture('search.json')) });
  const items = await runtime.invoke('tracking.search', ['海贼王'], logged);
  assert.equal(items[0].id, '7157');
  assert.equal(items[0].title, '海贼王');
});
