// MangaDex 内置源的测试：用接口的真实返回（裁剪过）喂给脚本，检查映射和请求参数。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) =>
  fs.readFileSync(new URL('./fixtures/mangadex/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(
  new URL('../../assets/sources/mangadex/main.js', import.meta.url),
  'utf8',
);

const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });

/** 按 URL 路由的假 MangaDex。记录收到的每个请求。 */
function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.pathname)) return typeof reply === 'function' ? reply(url) : reply;
    }
    return json('{"result":"error","errors":[{"detail":"no route"}]}', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

const listParams = (request) => new URL(request.url).searchParams;

// 样本是 MangaDex 的真实返回，id 以样本为准。
const SAMPLE_ID = JSON.parse(fixture('manga-list.json')).data[0].id;

test('describe：四个探索页、搜索筛选项和设置', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '热门', '高分', '新上架']);
  assert.equal(spec.search.optionList.length, 3);
  assert.equal(spec.search.optionList[0].default, 'relevance');
  assert.equal(spec.comic.loadInfo, true);
  assert.equal(spec.comic.resolvePage, true);
  assert.equal(spec.settings.lang.default, 'zh,zh-hk');
});

test('热门列表：请求参数、标题优先取中文、封面地址、翻页数', async () => {
  const { runtime, seen } = setup({ '^/manga$': json(fixture('manga-list.json')) });
  const page = await runtime.invoke('explore.1.load', [2], { config: { lang: 'zh,zh-hk', contentRating: 'safe,suggestive' } });

  const params = listParams(seen[0]);
  assert.equal(params.get('order[followedCount]'), 'desc');
  assert.equal(params.get('offset'), '20');
  assert.equal(params.get('limit'), '20');
  assert.deepEqual(params.getAll('availableTranslatedLanguage[]'), ['zh', 'zh-hk']);
  assert.deepEqual(params.getAll('contentRating[]'), ['safe', 'suggestive']);
  assert.deepEqual(params.getAll('includes[]'), ['cover_art', 'author']);

  assert.equal(page.maxPage, 33); // total 650 / 20
  assert.equal(page.comics.length, 2);
  const first = page.comics[0];
  assert.equal(first.id, SAMPLE_ID);
  assert.match(first.cover, new RegExp('^https://uploads\\.mangadex\\.org/covers/' + SAMPLE_ID + '/[^/]+\\.jpg\\.256\\.jpg$'));
  assert.equal(first.status, 'ongoing');
  assert.equal(first.description, '中文简介');
  assert.ok(first.title.length > 0);
});

test('选“全部语言”时不按语言过滤；高清封面用 512', async () => {
  const { runtime, seen } = setup({ '^/manga$': json(fixture('manga-list.json')) });
  const page = await runtime.invoke('explore.0.load', [1], { config: { lang: 'all', coverQuality: '512' } });
  assert.equal(listParams(seen[0]).getAll('availableTranslatedLanguage[]').length, 0);
  assert.match(page.comics[0].cover, /\.512\.jpg$/);
});

test('搜索：关键词、排序、状态和受众', async () => {
  const { runtime, seen } = setup({ '^/manga$': json(fixture('manga-list.json')) });
  await runtime.invoke('search.load', [' 阴之实力者 ', ['rating', 'completed', 'shounen'], 1]);
  const params = listParams(seen[0]);
  assert.equal(params.get('title'), '阴之实力者');
  assert.equal(params.get('order[rating]'), 'desc');
  assert.deepEqual(params.getAll('status[]'), ['completed']);
  assert.deepEqual(params.getAll('publicationDemographic[]'), ['shounen']);
});

test('没有关键词时按相关度排序会换成按关注数，“全部”选项不会带上筛选', async () => {
  const { runtime, seen } = setup({ '^/manga$': json(fixture('manga-list.json')) });
  await runtime.invoke('search.load', ['', ['relevance', 'any', 'any'], 1]);
  const params = listParams(seen[0]);
  assert.equal(params.get('title'), null);
  assert.equal(params.get('order[relevance]'), null);
  assert.equal(params.get('order[followedCount]'), 'desc');
  assert.equal(params.getAll('status[]').length, 0);
});

test('详情：标题、别名、作者、分组标签、章节', async () => {
  const { runtime, seen } = setup({
    '^/manga/[^/]+$': json(fixture('manga-detail.json')),
    '^/manga/[^/]+/feed$': json(fixture('feed.json')),
  });
  const details = await runtime.invoke('comic.loadInfo', [SAMPLE_ID], {
    config: { lang: 'zh,zh-hk' },
  });
  assert.equal(details.title, 'Kage no Jitsuryokusha ni Naritakute!');
  assert.ok(details.altTitles.includes('陰の実力者になりたくて！'));
  assert.deepEqual(details.authors, ['Sakano Anri', 'Aizawa Daisuke']);
  assert.equal(details.status, 'ongoing');
  assert.equal(details.url, 'https://mangadex.org/title/' + SAMPLE_ID);
  assert.ok(details.tags['类型'].length > 0);
  assert.deepEqual(details.tags['受众'], ['少年']);

  assert.equal(details.chapters.length, 5);
  const first = details.chapters[0];
  assert.equal(first.title, '第 75 话');
  assert.equal(first.number, 75);
  assert.equal(first.scanlator, '匿语汉化组');
  assert.equal(first.language, 'zh-hk');
  assert.equal(first.pageCount, 32);
  assert.equal(details.chapters[1].number, 76.1);

  const feed = listParams(seen.find((request) => request.url.includes('/feed')));
  assert.deepEqual(feed.getAll('translatedLanguage[]'), ['zh', 'zh-hk']);
  assert.equal(feed.get('limit'), '500');
  assert.equal(feed.get('order[chapter]'), 'asc');
});

test('章节超过一页时会继续翻页取全', async () => {
  const one = JSON.parse(fixture('feed.json'));
  const chapter = one.data[0];
  const make = (offset, count) => ({
    result: 'ok',
    response: 'collection',
    limit: 500,
    offset,
    total: 700,
    data: Array.from({ length: count }, (_, i) => ({ ...chapter, id: 'c' + (offset + i) })),
  });
  const { runtime, seen } = setup({
    '^/manga/[^/]+$': json(fixture('manga-detail.json')),
    '^/manga/[^/]+/feed$': (url) => json(JSON.stringify(
      url.searchParams.get('offset') === '0' ? make(0, 500) : make(500, 200),
    )),
  });
  const details = await runtime.invoke('comic.loadInfo', ['x']);
  assert.equal(details.chapters.length, 700);
  assert.equal(details.chapters[699].id, 'c699');
  assert.equal(seen.filter((request) => request.url.includes('/feed')).length, 2);
});

test('不可用的章节被跳过，外链章节带 externalUrl', async () => {
  const feed = JSON.parse(fixture('feed.json'));
  feed.data[0].attributes.isUnavailable = true;
  feed.data[1].attributes.externalUrl = 'https://mangaplus.shueisha.co.jp/viewer/1';
  feed.data[1].attributes.pages = 0;
  feed.total = feed.data.length;
  const { runtime } = setup({
    '^/manga/[^/]+$': json(fixture('manga-detail.json')),
    '^/manga/[^/]+/feed$': json(JSON.stringify(feed)),
  });
  const details = await runtime.invoke('comic.loadInfo', ['x']);
  assert.equal(details.chapters.length, feed.data.length - 1);
  assert.equal(details.chapters[0].externalUrl, 'https://mangaplus.shueisha.co.jp/viewer/1');
});

test('图片：原图与省流两种地址；同一章 10 分钟内复用服务器', async () => {
  const { runtime, seen } = setup({ '^/at-home/server/': json(fixture('at-home.json')) });
  const pages = await runtime.invoke('comic.loadPages', ['m', 'ch1']);
  assert.equal(pages.length, 3);
  assert.match(pages[0].url, /^https:\/\/[^/]+\.mangadex\.network\/data\/7c54156ad2e443ee34937c6a9c61bdc7\/1-.+\.png$/);
  assert.equal(pages[0].index, 0);
  assert.ok(pages[0].extra.fetchedAt > 0);

  await runtime.invoke('comic.loadPages', ['m', 'ch1']);
  assert.equal(seen.length, 1, '第二次应当命中缓存');

  const saver = await runtime.invoke('comic.loadPages', ['m', 'ch2'], { config: { dataSaver: true } });
  assert.match(saver[0].url, /\/data-saver\/7c54156ad2e443ee34937c6a9c61bdc7\/1-.+\.jpg$/);
});

test('resolvePage：没过期原样返回，过期了重新要服务器', async () => {
  const { runtime, seen } = setup({ '^/at-home/server/': json(fixture('at-home.json')) });
  const fresh = { index: 1, url: 'https://old/x', extra: { file: 'f.png', fetchedAt: Date.now() } };
  assert.deepEqual(await runtime.invoke('comic.resolvePage', ['m', 'ch1', fresh]), fresh);
  assert.equal(seen.length, 0);

  const stale = { index: 1, url: 'https://old/x', extra: { file: 'f.png', fetchedAt: Date.now() - 11 * 60 * 1000 } };
  const resolved = await runtime.invoke('comic.resolvePage', ['m', 'ch1', stale]);
  assert.equal(seen.length, 1);
  assert.match(resolved.url, /\.mangadex\.network\/data\/[0-9a-f]+\/f\.png$/);
  assert.equal(resolved.index, 1);
});

test('接口报错时给出可读的错误', async () => {
  const { runtime } = setup({ '^/manga$': json('{}', 429) });
  await assert.rejects(() => runtime.invoke('explore.0.load', [1]), (error) => {
    assert.equal(error.kind, 'network');
    assert.match(error.message, /限流/);
    return true;
  });
});

test('没有图片的章节报解析错误', async () => {
  const athome = JSON.parse(fixture('at-home.json'));
  athome.chapter.data = [];
  const { runtime } = setup({ '^/at-home/server/': json(JSON.stringify(athome)) });
  await assert.rejects(() => runtime.invoke('comic.loadPages', ['m', 'c']), /没有图片/);
});

test('搜索：被语言条件筛空时提示去源设置里改语言，真没有时照常返回空', async () => {
  const empty = JSON.stringify({ result: 'ok', data: [], total: 0 });
  const { runtime, seen } = setup({
    '^/manga$': (url) => json(url.searchParams.has('availableTranslatedLanguage[]')
      ? empty
      : JSON.stringify({ result: 'ok', data: [], total: url.searchParams.get('title') === 'frieren' ? 7 : 0 })),
  });
  await assert.rejects(
    runtime.invoke('search.load', ['frieren', [], 1], { config: { lang: 'zh,zh-hk' } }),
    /有 7 部相关作品.*章节语言/,
  );
  // 第二次查询不带语言条件、只要一条。
  const check = listParams(seen[1]);
  assert.equal(check.get('limit'), '1');
  assert.equal(check.getAll('availableTranslatedLanguage[]').length, 0);

  const none = await runtime.invoke('search.load', ['zzqqxx', [], 1], { config: { lang: 'zh,zh-hk' } });
  assert.deepEqual(none.comics, []);
  // 选了全部语言时不会再多查一次。
  const before = seen.length;
  const all = await runtime.invoke('search.load', ['frieren', [], 1], { config: { lang: 'all' } });
  assert.deepEqual(all.comics, []);
  assert.equal(seen.length, before + 1);
});
