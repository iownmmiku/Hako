// カドコミ（Comic Walker）内置源的测试。样本按 2026-12 官网网页接口的响应裁剪。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/comicwalker/' + name, import.meta.url), 'utf8');
const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    const url = new URL(request.url);
    seen.push(request);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.host + url.pathname + url.search)) {
        return typeof reply === 'function' ? reply(url, request) : reply;
      }
    }
    return json('{"message":"not found"}', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(fs.readFileSync(new URL('../../assets/sources/comicwalker/main.js', import.meta.url), 'utf8'));
  return { runtime, seen };
}

test('清单与脚本对得上，空关键词不发请求', async () => {
  const { runtime, seen } = setup();
  const manifest = JSON.parse(fs.readFileSync(new URL('../../assets/sources/comicwalker/manifest.json', import.meta.url), 'utf8'));
  assert.equal(manifest.id, 'comicwalker');
  assert.equal(manifest.nsfw, false);
  assert.deepEqual(runtime.describe().explore.map((part) => part.title), ['ランキング', '新着']);
  const page = await runtime.invoke('search.load', ['  ', [], 1]);
  assert.deepEqual(page.comics, []);
  assert.equal(seen.length, 0);
});

test('排行：按页取 limit/offset，去重，页数最多 20', async () => {
  const { runtime, seen } = setup({ 'comic-walker\\.com/api/ranking\\?': json(fixture('ranking.json')) });
  const page = await runtime.invoke('explore.0.load', [2]);
  const url = new URL(seen[0].url);
  assert.equal(url.pathname, '/api/ranking');
  assert.equal(url.searchParams.get('limit'), '30');
  assert.equal(url.searchParams.get('offset'), '30');
  assert.equal(seen[0].headers['X-API-Environment-Key'], undefined);
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, 'KC_019661_S');
  assert.equal(page.comics[0].title, '死にたがりの王女');
  assert.equal(page.comics[0].subtitle, '作画A・原作B');
  assert.equal(page.comics[0].description, 'さようなら、私をいらないと捨てた祖国の皆様。');
  assert.equal(page.comics[0].cover, 'https://cdn.comic-walker.com/integration/cdpf/resources/019661/resized/a98a.jpg');
  assert.equal(page.maxPage, 20);
  const beyond = await runtime.invoke('explore.0.load', [21]);
  assert.deepEqual(beyond.comics, []);
  assert.equal(seen.length, 1);
});

test('新着：页数按 pagination.total 算，没有简介时用レーベル', async () => {
  const { runtime } = setup({ 'comic-walker\\.com/api/comics/new\\?': json(fixture('new.json')) });
  const page = await runtime.invoke('explore.1.load', [1]);
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, 'KC_006487_S');
  assert.equal(page.comics[0].description, 'FLOS COMIC');
  assert.equal(page.maxPage, 7);
});

test('搜索：带 keywords/limit/offset 请求官网接口', async () => {
  const { runtime, seen } = setup({ 'comic-walker\\.com/api/search/keywords\\?': json(fixture('search.json')) });
  const page = await runtime.invoke('search.load', ['ダンジョン飯', [], 2]);
  const url = new URL(seen[0].url).searchParams;
  assert.equal(url.get('keywords'), 'ダンジョン飯');
  assert.equal(url.get('limit'), '30');
  assert.equal(url.get('offset'), '30');
  assert.equal(page.comics[0].id, 'KC_000393_S');
  assert.equal(page.comics[0].subtitle, '九井諒子');
  assert.equal(page.comics[0].description, 'ハルタ');
  assert.equal(page.maxPage, 2);
});

test('详情：作品信息、合并去重后的目录按话序排，每话都带官网链接', async () => {
  const { runtime, seen } = setup({
    'comic-walker\\.com/api/contents/details/work\\?workCode=KC_000393_S$': json(fixture('work.json')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['KC_000393_S']);
  assert.equal(details.title, 'ダンジョン飯');
  assert.equal(details.subtitle, '九井諒子');
  assert.equal(details.description, '待ってろドラゴン、ステーキにしてやる！\nダンジョンの奥深くへ。');
  assert.equal(details.url, 'https://comic-walker.com/detail/KC_000393_S');
  assert.deepEqual(details.tags, {
    '作者': ['九井諒子'],
    'ジャンル': ['青年'],
    'タグ': ['グルメ', '冒険'],
    '状態': ['完結'],
  });
  assert.deepEqual(details.chapters.map((chapter) => chapter.title), [
    '第1話 水炊き',
    '🔒 第6話-1 動く鎧-1-',
    '🔒 第51話-2 ダンプリング -2-',
  ]);
  assert.equal(details.chapters[0].id, 'KC_0003930000100011_E');
  assert.equal(details.chapters[0].publishedAt, '2025-01-10T02:00:00Z');
  assert.deepEqual(details.chapters.map((chapter) => chapter.externalUrl), [
    'https://comic-walker.com/detail/KC_000393_S/episodes/KC_0003930000100011_E',
    'https://comic-walker.com/detail/KC_000393_S/episodes/KC_0003930000600011_E',
    'https://comic-walker.com/detail/KC_000393_S/episodes/KC_0003930005800021_E',
  ]);
  assert.equal(seen.length, 1);
});

test('详情：官网链接形式的 id 也能读，作品不存在时报错', async () => {
  const { runtime } = setup({
    'comic-walker\\.com/api/contents/details/work\\?workCode=KC_000393_S$': json(fixture('work.json')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['https://comic-walker.com/detail/KC_000393_S']);
  assert.equal(details.id, 'KC_000393_S');
  await assert.rejects(runtime.invoke('comic.loadInfo', ['KC_999999_S']), /没有这个页面/);
});

test('不在应用里取图：loadPages 直接报错，不发请求', async () => {
  const { runtime, seen } = setup();
  await assert.rejects(runtime.invoke('comic.loadPages', ['KC_000393_S', 'KC_0003930000100011_E']), /请到官网看/);
  assert.equal(seen.length, 0);
});
