// WeebCentral 内置源的测试：样本按站点当前页面结构裁剪，标题和 id 用的是真实条目。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/weebcentral/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/weebcentral/main.js', import.meta.url), 'utf8');

const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    const key = url.host + url.pathname + (url.search || '');
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(key)) return typeof reply === 'function' ? reply(url, request) : reply;
    }
    return html('<html><body>404</body></html>', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：两栏探索，不需要设置', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['人气', '最近更新']);
  assert.equal(spec.settings, null);
});

test('列表：解析 id、标题和 webp 封面，偏移按 32 条算', async () => {
  const { runtime, seen } = setup({ '/search/data': html(fixture('list.html')) });
  const page = await runtime.invoke('explore.0.load', [2]);
  const url = new URL(seen[0].url);
  assert.equal(url.pathname, '/search/data');
  assert.equal(url.searchParams.get('offset'), '32');
  assert.equal(url.searchParams.get('limit'), '32');
  assert.equal(url.searchParams.get('sort'), 'Popularity');
  assert.equal(url.searchParams.get('order'), 'Descending');
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, '01J76XY7P3BCR7KJ37JYTBC42X/Kubera');
  assert.equal(page.comics[0].title, 'Kubera');
  assert.equal(page.comics[0].cover, 'https://temp.compsci88.com/cover/normal/01J76XY7P3BCR7KJ37JYTBC42X.webp');
  assert.equal(page.comics[1].title, 'One Piece');

  await runtime.invoke('explore.1.load', [1]);
  assert.equal(new URL(seen[1].url).searchParams.get('sort'), 'Latest Updates');
  assert.equal(new URL(seen[1].url).searchParams.get('offset'), '0');
});

test('搜索：空关键词不发请求，有关键词时带上 text 和排序', async () => {
  const { runtime, seen } = setup({ '/search/data': html(fixture('list.html')) });
  const empty = await runtime.invoke('search.load', ['   ', [], 1]);
  assert.deepEqual(empty.comics, []);
  assert.equal(seen.length, 0);

  const page = await runtime.invoke('search.load', ['one piece', [], 2]);
  const url = new URL(seen[0].url);
  assert.equal(url.searchParams.get('text'), 'one piece');
  assert.equal(url.searchParams.get('offset'), '32');
  assert.ok(page.comics.length >= 1);
});

test('详情：标题、封面、作者、题材、状态和简介，目录旧的在前', async () => {
  const { runtime, seen } = setup({
    '/series/01J76XY7E9FNDZ1DBBM6PBJPFK/One-Piece$': html(fixture('detail.html')),
    '/series/01J76XY7E9FNDZ1DBBM6PBJPFK/full-chapter-list$': html(fixture('chapters.html')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['01J76XY7E9FNDZ1DBBM6PBJPFK/One-Piece']);
  assert.equal(details.title, 'One Piece');
  assert.match(details.cover, /^https:\/\/temp\.compsci88\.com\/cover\/fallback\/.+\.jpg$/);
  assert.deepEqual(details.authors, ['ODA Eiichiro']);
  assert.deepEqual(details.tags['类型'], ['Action', 'Adventure']);
  assert.equal(details.status, 'ongoing');
  assert.match(details.description, /Read One Piece Manga online/);
  assert.equal(details.url, 'https://weebcentral.com/series/01J76XY7E9FNDZ1DBBM6PBJPFK/One-Piece');
  assert.deepEqual(details.chapters.map((chapter) => chapter.number), [1199.5, 1200, 1201]);
  assert.equal(details.chapters[0].title, 'Chapter 1199.5');
  assert.equal(details.chapters[2].id, '01M90J88AA6N6JJXB1K4ZKJSP8');
  assert.equal(seen[1].url, 'https://weebcentral.com/series/01J76XY7E9FNDZ1DBBM6PBJPFK/full-chapter-list');
});

test('详情：只给了作品 id 没有别名时也能拼出详情页', async () => {
  const { runtime, seen } = setup({
    '/series/01J76XY7E9FNDZ1DBBM6PBJPFK$': html(fixture('detail.html')),
    '/series/01J76XY7E9FNDZ1DBBM6PBJPFK/full-chapter-list$': html(fixture('chapters.html')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['01J76XY7E9FNDZ1DBBM6PBJPFK']);
  assert.equal(details.title, 'One Piece');
  assert.equal(seen[0].url, 'https://weebcentral.com/series/01J76XY7E9FNDZ1DBBM6PBJPFK');
});

test('图片：跳过站点静态资源，去重后按顺序给下标', async () => {
  const { runtime, seen } = setup({
    '/chapters/01M90J88AA6N6JJXB1K4ZKJSP8/images': html(fixture('images.html')),
  });
  const pages = await runtime.invoke('comic.loadPages', ['01J76XY7E9FNDZ1DBBM6PBJPFK/One-Piece', '01M90J88AA6N6JJXB1K4ZKJSP8']);
  assert.equal(pages.length, 3);
  assert.deepEqual(pages.map((page) => page.index), [0, 1, 2]);
  assert.ok(pages.every((page) => page.url.startsWith('https://scans-hot.planeptune.us/manga/One-Piece/')));
  assert.equal(new URL(seen[0].url).searchParams.get('reading_style'), 'long_strip');
  assert.equal(new URL(seen[0].url).searchParams.get('current_page'), '1');
});

test('图片：没有图时报结构可能变了', async () => {
  const { runtime } = setup({ '/images': html('<html><body><section></section></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['a/b', 'c']), /没有图片/);
});

test('被 Cloudflare 拦住时给出可读的提示', async () => {
  const blocked = html('<html><head><title>Attention Required! | Cloudflare</title></head><body>Ray ID</body></html>', 403);
  const { runtime } = setup({ '/search/data': blocked });
  await assert.rejects(runtime.invoke('explore.0.load', [1]), /临时拦截|人机验证/);
});
