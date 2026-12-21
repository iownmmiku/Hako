// ComicFury 内置源的测试：样本按站点真实结构裁剪（首页推荐、搜索结果、资料页、归档、漫画页）。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/comicfury/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/comicfury/main.js', import.meta.url), 'utf8');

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

test('describe：推荐一栏', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['推荐']);
});

test('首页推荐：slug 来自 goto.php 的 url，封面按书名匹配', async () => {
  const { runtime } = setup({ '^www\\.comicfury\\.com/$': html(fixture('home.html')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, 'betrayersofgods');
  assert.equal(page.comics[0].title, 'Betrayers of Gods');
  assert.equal(page.comics[0].cover, 'https://www.comicfury.com/comicavatars/466/95114_1795031515b162014c400d400f300118.webp');
  assert.equal(page.maxPage, 1);

  const beyond = await runtime.invoke('explore.0.load', [2]);
  assert.deepEqual(beyond.comics, []);
});

test('搜索：用 combinedquery，解析标题、slug 和封面', async () => {
  const { runtime, seen } = setup({ '/search\\.php': html(fixture('search.html')) });
  const page = await runtime.invoke('search.load', ['test', [], 1]);
  const url = new URL(seen[0].url);
  assert.equal(url.pathname, '/search.php');
  assert.equal(url.searchParams.get('vr'), '1');
  assert.equal(url.searchParams.get('combinedquery'), 'test');
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, 'babbletest');
  assert.equal(page.comics[0].title, 'test test test');
  assert.equal(page.comics[0].cover, 'https://www.comicfury.com/images/default-avatar-dark.svg');
  assert.equal(page.comics[1].cover, 'https://www.comicfury.com/comicavatars/999/demo.webp');

  const empty = await runtime.invoke('search.load', ['', [], 1]);
  assert.deepEqual(empty.comics, []);
});

test('详情：资料页拿书名、简介、封面，归档页拿章节', async () => {
  const { runtime, seen } = setup({
    '/comicprofile\\.php': html(fixture('profile.html')),
    '/read/evsstupidstuff/archive': html(fixture('archive.html')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['evsstupidstuff']);
  assert.equal(details.title, "Ev's stupid stuff");
  assert.equal(details.description, 'Stupid bits and bobs by a stupid guy.');
  assert.equal(
    details.cover,
    'https://www.comicfury.com/comicavatars/466/94566_1794198156b169320c400d400f1980733906.webp',
  );
  assert.deepEqual(details.chapters.map((chapter) => chapter.id), ['3147847', '3150659']);
  assert.deepEqual(details.chapters.map((chapter) => chapter.title), ['first comic', 'coding']);
  assert.equal(seen[1].url, 'https://www.comicfury.com/read/evsstupidstuff/archive');
});

test('图片：只取 img.comicfury.com/comics/ 下的正文图，去重', async () => {
  const { runtime, seen } = setup({ '/read/evsstupidstuff/comics/3147847': html(fixture('chapter.html')) });
  const pages = await runtime.invoke('comic.loadPages', ['evsstupidstuff', '3147847']);
  assert.equal(pages.length, 2);
  assert.equal(pages[0].url, 'https://img.comicfury.com/comics/466/94566a1794198052b169320f1232938422.png');
  assert.equal(pages[1].index, 1);
  assert.equal(seen[0].url, 'https://www.comicfury.com/read/evsstupidstuff/comics/3147847');
});

test('没有正文图时报结构可能变了', async () => {
  const { runtime } = setup({ '/read/x/comics/1': html('<html><body><img src="/images/cftransp2.png"></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['x', '1']), /没有图片/);
});
