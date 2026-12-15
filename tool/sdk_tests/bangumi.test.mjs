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
    extra: { medium: 'book' },
  });
  // 没有中文名、没有封面、没有评分的条目也能正常映射。
  assert.deepEqual(page.comics[1], { id: '1234', title: 'スパイファミリー', tags: [], extra: { medium: 'book' } });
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

test('动漫、小说分区和动画搜索传入对应类别', async () => {
  const {runtime,seen}=setup({
    '^GET /v0/subjects$':json(fixture('search.json')),
    '^POST /v0/search/subjects$':json(fixture('search.json')),
  });
  await runtime.invoke('community.browse',['anime','rank',1]);
  await runtime.invoke('community.browse',['novel','rank',2]);
  await runtime.invoke('search.load',['海贼王',['match','anime'],1]);
  assert.match(seen[0].url,/type=2&sort=rank/);
  assert.match(seen[1].url,/type=1&cat=1002&sort=rank&limit=20&offset=20/);
  assert.deepEqual(JSON.parse(seen[2].body).filter,{type:[2],nsfw:false});
});

test('评分分布、短评分页和不向评论主机附带登录信息', async () => {
  const {runtime,seen}=setup({
    '^GET /v0/subjects/7157$':json(fixture('subject.json')),
    '^GET /p1/subjects/7157/comments$':json(JSON.stringify({total:21,data:[{id:42,user:{nickname:'读者'},comment:'很好看',rate:9,updatedAt:1700000000}]})),
  });
  const item=await runtime.invoke('comic.loadInfo',['7157']);
  assert.equal(item.extra.votes,9876);
  assert.equal(item.extra.distribution[10],1000);
  const comments=await runtime.invoke('community.comments',['7157',2],logged);
  assert.equal(comments.data[0].user,'读者');
  assert.equal(comments.data[0].rate,9);
  assert.equal(comments.data[0].comment,'很好看');
  assert.equal(seen[1].url,'https://next.bgm.tv/p1/subjects/7157/comments?limit=20&offset=20');
  assert.equal(seen[1].headers?.Authorization,undefined);
});

test('放送表、人物、关联作品及分集查询均为公开访问', async () => {
  const { runtime, seen } = setup({
    '^GET /calendar$': json('[{"weekday":{"id":1},"items":[]}]'),
    '^GET /v0/subjects/42/(persons|subjects|characters)$': json('[{"id":321}]'),
    '^GET /v0/episodes$': json('{"total":101,"data":[{"sort":101}]}'),
  });
  const week = await runtime.invoke('community.calendar', [], logged);
  assert.equal(week[0].weekday.id, 1);
  for (const type of ['persons','subjects','characters']) {
    const rows = await runtime.invoke('community.info', ['42',type], logged);
    assert.equal(rows[0].id,321);
  }
  await assert.rejects(() => runtime.invoke('community.info',['42','unknown']));
  const page = await runtime.invoke('community.episodes',['42',2],logged);
  assert.equal(page.data[0].sort,101);
  assert.match(seen.at(-1).url,/subject_id=42&type=0&limit=100&offset=100/);
  assert.ok(seen.every(r => !r.headers?.Authorization));
});

test('怪物转生同名动画与漫画保留类型及条目 ID', async () => {
  const data = [{id:455345,type:2,name_cn:'怪物转生'}, {id:129524,type:1,name_cn:'怪物转生'}];
  const {runtime}=setup({'^POST /v0/search/subjects$':json(JSON.stringify({data,total:2}))});
  const page=await runtime.invoke('search.load',['怪物转生',['match','anime'],1]);
  assert.deepEqual(page.comics.map(c=>[c.id,c.extra.medium]),[['455345','anime'],['129524','book']]);
});

test('长评与讨论按页请求，只返回列表所需信息，长评使用日志 ID', async () => {
  const user = { nickname: '样例作者', username: 'unused', id: 111 };
  const { runtime, seen } = setup({
    '^GET /p1/subjects/42/reviews$': json(JSON.stringify({
      total: 21, data: [{ id: 10, user, entry: {
        id: 91, title: '章节随想', summary: '一段摘要', createdAt: 100, updatedAt: 200, replies: 3,
      } }],
    })),
    '^GET /p1/subjects/42/topics$': json(JSON.stringify({
      total: 41, data: [{ id: 92, creator: user, title: '下一话猜想', createdAt: 300, replyCount: 7 }],
    })),
  });
  assert.deepEqual(await runtime.invoke('community.reviews', ['42', 2], logged), {
    total: 21, data: [{
      id: '91', user: '样例作者', title: '章节随想', summary: '一段摘要', updatedAt: 200, replyCount: 3,
    }],
  });
  assert.deepEqual(await runtime.invoke('community.topics', ['42', 3], logged), {
    total: 41, data: [{ id: '92', user: '样例作者', title: '下一话猜想', updatedAt: 300, replyCount: 7 }],
  });
  assert.deepEqual(seen.map(r => r.url), [
    'https://next.bgm.tv/p1/subjects/42/reviews?limit=20&offset=20',
    'https://next.bgm.tv/p1/subjects/42/topics?limit=20&offset=40',
  ]);
  assert.ok(seen.every(r => !r.headers?.Authorization));
});

test('长评合并正文和评论，楼中楼紧随父楼，删除内容不下发', async () => {
  const { runtime, seen } = setup({
    '^GET /p1/blogs/91$': json(JSON.stringify({
      id: 91, title: '长评标题', content: '[b]一段正文[/b]', user: { nickname: '作者', id: 5 },
      createdAt: 100, replies: 2, views: 1000,
    })),
    '^GET /p1/blogs/91/comments$': json(JSON.stringify([{
      id: 11, createdAt: 200, user: { nickname: '读者' }, state: 0, content: '一楼', replies: [
        { id: 12, createdAt: 300, user: { username: 'unused' }, state: 2, content: '已撤回的文字' },
      ],
    }])),
  });
  assert.deepEqual(await runtime.invoke('community.review', ['91'], logged), {
    id: '91', title: '长评标题', content: '[b]一段正文[/b]', user: '作者', createdAt: 100,
    replies: [
      { id: '11', user: '读者', createdAt: 200, state: 0, content: '一楼', nested: false },
      { id: '12', user: '匿名', createdAt: 300, state: 2, content: '', nested: true },
    ],
  });
  assert.equal(seen.length, 2);
  assert.ok(seen.every(r => new URL(r.url).host === 'next.bgm.tv' && !r.headers?.Authorization));
});

test('讨论首楼只作为正文，保留首楼的子回复和后续楼层', async () => {
  const creator = { nickname: '发帖人', id: 13 };
  const { runtime, seen } = setup({
    '^GET /p1/subjects/-/topics/92$': json(JSON.stringify({
      id: 92, title: '话题', creator, createdAt: 100, replies: [
        { id: 21, content: '开场', state: 0, creator, replies: [
          { id: 22, content: '跟帖', createdAt: 200, creator: { nickname: '回帖人' }, state: 0 },
        ] },
        { id: 23, content: '下一楼', createdAt: 300, creator, state: 0, replies: [] },
      ],
    })),
  });
  assert.deepEqual(await runtime.invoke('community.topic', ['92'], logged), {
    id: '92', title: '话题', user: '发帖人', createdAt: 100, state: 0, content: '开场',
    replies: [
      { id: '22', user: '回帖人', createdAt: 200, state: 0, content: '跟帖', nested: true },
      { id: '23', user: '发帖人', createdAt: 300, state: 0, content: '下一楼', nested: false },
    ],
  });
  assert.equal(seen[0].url, 'https://next.bgm.tv/p1/subjects/-/topics/92');
  assert.equal(seen[0].headers?.Authorization, undefined);
});

test('讨论主楼删除后不返回原文，仍保留后续回复', async () => {
  const { runtime } = setup({
    '^GET /p1/subjects/-/topics/93$': json(JSON.stringify({
      id: 93, replies: [
        { id: 31, content: '撤回前', state: 1 },
        { id: 32, content: '第二楼', state: 0 },
      ],
    })),
  });
  const topic = await runtime.invoke('community.topic', ['93']);
  assert.equal(topic.state, 1);
  assert.equal(topic.content, '');
  assert.deepEqual(topic.replies.map(row => row.content), ['第二楼']);
});

test('两个列表可以为空，日志没有评论或帖子没有楼层时仍能读取', async () => {
  const { runtime, seen } = setup({
    '^GET /p1/subjects/42/(reviews|topics)$': json('{"data":[],"total":0}'),
    '^GET /p1/blogs/91$': json('{"id":91,"content":"独白"}'),
    '^GET /p1/blogs/91/comments$': json('[]'),
    '^GET /p1/subjects/-/topics/92$': json('{"id":92,"replies":[]}'),
  });
  for (const method of ['reviews', 'topics']) {
    assert.deepEqual(await runtime.invoke('community.' + method, ['42', 1]), { data: [], total: 0 });
    assert.match(seen.at(-1).url, /limit=20&offset=0$/);
  }
  const blog = await runtime.invoke('community.review', ['91']);
  assert.equal(blog.content, '独白');
  assert.deepEqual(blog.replies, []);
  const topic = await runtime.invoke('community.topic', ['92']);
  assert.equal(topic.content, '');
  assert.deepEqual(topic.replies, []);
});

test('长评回复请求失败时整篇报错，避免用缺失回复的结果覆盖缓存', async () => {
  const { runtime } = setup({
    '^GET /p1/blogs/91$': json('{"id":91,"content":"新内容"}'),
    '^GET /p1/blogs/91/comments$': empty(503),
  });
  await assert.rejects(() => runtime.invoke('community.review', ['91']), error => error.kind === 'network');
});
