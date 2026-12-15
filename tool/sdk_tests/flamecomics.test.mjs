// Flame Comics 内置源的测试：样本按站点真实结构裁剪（JSON-LD 目录、CDN 取图）。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/flamecomics/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/flamecomics/main.js', import.meta.url), 'utf8');

const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });
const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    const key = url.host + url.pathname;
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(key)) return typeof reply === 'function' ? reply(url, request) : reply;
    }
    return html('<html><body>404</body></html>', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：三栏探索', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['全部作品', '连载中', '已完结']);
});

test('作品表：封面拼 CDN 地址，分页按 24 条，只请求一次', async () => {
  const { runtime, seen } = setup({ '/api/series$': json(fixture('series.json')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 3);
  assert.equal(page.maxPage, 1);
  const first = page.comics[0];
  assert.equal(first.id, '2');
  assert.equal(first.title, "Omniscient Reader's Viewpoint");
  assert.equal(first.cover, 'https://cdn.flamecomics.xyz/uploads/images/series/2/thumbnail.png');
  assert.equal(first.status, 'ongoing');

  await runtime.invoke('explore.2.load', [1]);
  assert.equal(seen.length, 1, '作品表用缓存');
});

test('按状态分栏，搜索在作品表里按标题过滤', async () => {
  const { runtime } = setup({ '/api/series$': json(fixture('series.json')) });
  const completed = await runtime.invoke('explore.2.load', [1]);
  assert.deepEqual(completed.comics.map((comic) => comic.title), ['Return of The Frozen Player']);

  const search = await runtime.invoke('search.load', ['frozen', [], 1]);
  assert.deepEqual(search.comics.map((comic) => comic.id), ['153']);
  const none = await runtime.invoke('search.load', ['没有这个', [], 1]);
  assert.deepEqual(none.comics, []);
});

test('详情：从 __NEXT_DATA__ 取全量目录，按话号升序；封面、作者、别名也对', async () => {
  const { runtime } = setup({ '/series/2$': html(fixture('detail.html')) });
  const details = await runtime.invoke('comic.loadInfo', ['2']);
  assert.equal(details.title, "Omniscient Reader's Viewpoint");
  assert.equal(details.cover, 'https://cdn.flamecomics.xyz/uploads/images/series/2/thumbnail.png');
  assert.deepEqual(details.altTitles, ['全知读者', 'ORV']);
  assert.deepEqual(details.authors, ['Sing-Shong', 'Sleepy-C']);
  assert.deepEqual(details.tags['类型'], ['Action', 'Fantasy']);
  assert.equal(details.status, 'ongoing');
  assert.deepEqual(details.chapters.map((chapter) => chapter.number), [0, 318, 319]);
  assert.equal(details.chapters[0].id, '0c9db8012fbd1257');
  assert.equal(details.chapters[2].title, 'Demon King of Salvation (Part 1)');
  assert.equal(details.chapters[0].title, 'Prologue');
});

test('详情：没有 __NEXT_DATA__ 时退回 JSON-LD 目录', async () => {
  const { runtime } = setup({ '/series/2$': html(fixture('detail-ld.html')) });
  const details = await runtime.invoke('comic.loadInfo', ['2']);
  assert.equal(details.title, "Omniscient Reader's Viewpoint");
  assert.equal(details.cover, 'https://cdn.flamecomics.xyz/uploads/images/series/2/thumbnail.png');
  assert.deepEqual(details.authors, ['Sing-Shong']);
  assert.equal(details.status, 'ongoing');
  assert.deepEqual(details.chapters.map((chapter) => chapter.number), [0, 319]);
});

test('图片：只取这一话目录下的，去重并跳过封面和站点素材', async () => {
  const { runtime, seen } = setup({ '/series/2/4428f2e8e4e7a96a$': html(fixture('chapter.html')) });
  const pages = await runtime.invoke('comic.loadPages', ['2', '4428f2e8e4e7a96a']);
  assert.equal(pages.length, 3);
  assert.deepEqual(pages.map((page) => page.index), [0, 1, 2]);
  assert.ok(pages.every((page) => page.url.includes('/series/2/4428f2e8e4e7a96a/')));
  assert.equal(pages[2].url, 'https://cdn.flamecomics.xyz/uploads/images/series/2/4428f2e8e4e7a96a/ORV-316-02.webp');
  assert.equal(seen[0].url, 'https://flamecomics.xyz/series/2/4428f2e8e4e7a96a');
});

test('图片：没有正文图时报错', async () => {
  const { runtime } = setup({ '/series/2/x$': html('<html><body><img src="https://cdn.flamecomics.xyz/assets/read/read_on_flame_1.webp"></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['2', 'x']), /没有图片/);
});

test('没有 JSON-LD 目录的作品直接报错', async () => {
  const { runtime } = setup({ '/series/7$': html('<html><body><h1>空</h1></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadInfo', ['7']), /没有可读的章节/);
});
