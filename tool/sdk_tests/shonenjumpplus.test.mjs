// 少年ジャンプ＋内置源的测试。样本按 2026-12 的真实页面/接口裁剪。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/shonenjumpplus/' + name, import.meta.url), 'utf8');
const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });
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
    return html('没有这个页面', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(fs.readFileSync(new URL('../../assets/sources/shonenjumpplus/main.js', import.meta.url), 'utf8'));
  return { runtime, seen };
}

test('清单与脚本对得上，空关键词不发请求', async () => {
  const { runtime, seen } = setup();
  const manifest = JSON.parse(fs.readFileSync(new URL('../../assets/sources/shonenjumpplus/manifest.json', import.meta.url), 'utf8'));
  assert.equal(manifest.id, 'shonenjumpplus');
  assert.equal(manifest.nsfw, false);
  assert.deepEqual(runtime.describe().explore.map((part) => part.title), ['更新', '連載作品', '短篇作品', '完結作品']);
  const page = await runtime.invoke('search.load', ['   ', [], 1]);
  assert.deepEqual(page.comics, []);
  assert.equal(seen.length, 0);
});

test('首页：从卡片里的 episode 链接、封面和 series-thumbnail 地址解析', async () => {
  const { runtime } = setup({ '^shonenjumpplus\\.com/$': html(fixture('home.html')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, 'web:9876543210987654');
  assert.equal(page.comics[0].title, '呪術廻戦');
  assert.equal(page.comics[0].cover, 'https://cdn-ak-img.shonenjumpplus.com/public/series-thumbnail/9876543210987654-abc');
  assert.equal(page.comics[0].subtitle, '芥見下々');
  assert.equal(page.comics[1].id, 'web:1111222233334444');
});

test('搜索：q 加页码，maxPage 取分页链接里最大的 page', async () => {
  const { runtime, seen } = setup({ 'shonenjumpplus\\.com/search': html(fixture('search.html')) });
  const page = await runtime.invoke('search.load', ['呪術廻戦', [], 2]);
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('q'), '呪術廻戦');
  assert.equal(params.get('page'), '2');
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, 'web:9876543210987654');
  assert.equal(page.maxPage, 3);
});

test('详情：目录接口分页、作品信息和锁定章节标记', async () => {
  const { runtime } = setup({
    'shonenjumpplus\\.com/api/viewer/readable_product_pagination_information': json(fixture('info.json')),
    'shonenjumpplus\\.com/api/viewer/pagination_readable_products': json(fixture('list.json')),
    'shonenjumpplus\\.com/episode/123456789012345$': html(fixture('episode1.html')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['web:9876543210987654']);
  assert.equal(details.title, '呪術廻戦');
  assert.equal(details.subtitle, '芥見下々');
  assert.equal(details.cover, 'https://cdn.example/thumb.jpg');
  assert.equal(details.description, '简介文字');
  assert.deepEqual(details.chapters.map((chapter) => chapter.title), ['第1話 両面宿儺', '第2話 秘密【官网需权限】']);
  assert.deepEqual(details.chapters.map((chapter) => chapter.id), ['123456789012345', '123456789012346']);
  assert.deepEqual(details.chapters.map((chapter) => chapter.externalUrl), [
    'https://shonenjumpplus.com/episode/123456789012345',
    'https://shonenjumpplus.com/episode/123456789012346',
  ]);
});

test('不在应用里取图：loadPages 直接报错，不发请求', async () => {
  const { runtime, seen } = setup();
  await assert.rejects(runtime.invoke('comic.loadPages', ['web:9876543210987654', '123456789012345']), /请到官网看/);
  assert.equal(seen.length, 0);
});
