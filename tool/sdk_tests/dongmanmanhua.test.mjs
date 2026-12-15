// 咚漫内置源的测试：用真实页面裁剪出来的片段（标题、作者保留原样）喂给脚本。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/dongmanmanhua/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/dongmanmanhua/main.js', import.meta.url), 'utf8');

const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.host + url.pathname + (url.search || ''))) {
        return typeof reply === 'function' ? reply(url, request) : reply;
      }
    }
    return html('<html><body>没有这个页面</body></html>', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

/** 把真实的条目片段复制成 n 条，用来验证本地分页。 */
function repeatItems(count) {
  const source = fixture('search.html');
  const item = /<li[\s\S]*?<\/li>/.exec(source)[0];
  const items = [];
  for (let i = 1; i <= count; i++) {
    items.push(
      item
        .replace(/title_no=\d+/g, 'title_no=' + (1000 + i))
        .replace(/<p class="subj">[\s\S]*?<\/p>/, '<p class="subj">测试作品 ' + i + '</p>'),
    );
  }
  return '<html><body><ul class="lst_type1 _titleListArea">' + items.join('\n') + '</ul></body></html>';
}

test('describe：两个探索页，没有需要用户填的设置', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['每日更新', '人气榜']);
  assert.equal(spec.settings, null);
});

test('搜索：带上关键词和页码，解析出 id、标题、作者、封面和题材', async () => {
  const { runtime, seen } = setup({ '^www\\.dongmanmanhua\\.cn/search': html(fixture('search.html')) });
  const page = await runtime.invoke('search.load', ['海贼', [], 2]);
  const url = new URL(seen[0].url);
  assert.equal(url.pathname, '/search');
  assert.equal(url.searchParams.get('keyword'), '海贼');
  assert.equal(url.searchParams.get('page'), '2');
  assert.ok(page.comics.length >= 2);
  const first = page.comics[0];
  assert.match(first.id, /^\d+$/);
  assert.ok(first.title.length > 0);
  assert.match(first.cover, /^https:\/\/cdn\.dongmanmanhua\.cn\/.+\.(?:jpg|png)$/);
  assert.ok(first.subtitle.length > 0, '作者放在副标题里');
  assert.ok(first.tags.length > 0, '题材标签');

  const { runtime: quiet, seen: quietSeen } = setup();
  const empty = await quiet.invoke('search.load', ['  ', [], 1]);
  assert.deepEqual(empty.comics, []);
  assert.equal(quietSeen.length, 0, '空关键词不发请求');
});

test('搜索：只认结果列表，页面下方的固定推荐不算', async () => {
  const recommend =
    '<ul class="lst_type1"><li><a href="//www.dongmanmanhua.cn/FANTASY/moren/list?title_no=999">' +
    '<div class="pic_area"><img src="https://cdn.dongmanmanhua.cn/999.jpg" alt=""></div>' +
    '<div class="info_area"><p class="genre">奇幻</p><p class="subj">固定推荐</p></div></a></li></ul>';
  const { runtime } = setup({ '^www\\.dongmanmanhua\\.cn/search': html(fixture('search.html') + recommend) });
  const page = await runtime.invoke('search.load', ['海贼', [], 1]);
  assert.ok(page.comics.length >= 2);
  assert.ok(page.comics.every((comic) => comic.title !== '固定推荐'), '推荐位不进搜索结果');
  assert.ok(page.comics.every((comic) => comic.id !== '999'));
});

test('每日更新：站点一次给全站作品，本地按 48 条分页', async () => {
  const { runtime, seen } = setup({ '^www\\.dongmanmanhua\\.cn/dailySchedule': html(repeatItems(50)) });
  const first = await runtime.invoke('explore.0.load', [1]);
  assert.equal(first.comics.length, 48);
  assert.equal(first.maxPage, 2);
  assert.equal(first.comics[0].title, '测试作品 1');

  const second = await runtime.invoke('explore.0.load', [2]);
  assert.equal(second.comics.length, 2);
  assert.equal(seen.length, 1, '第二次分页用缓存，不再请求');
});

test('人气榜：只有一页', async () => {
  const { runtime, seen } = setup({ '^www\\.dongmanmanhua\\.cn/top': html(fixture('search.html')) });
  const page = await runtime.invoke('explore.1.load', [1]);
  assert.ok(page.comics.length >= 2);
  assert.equal(page.maxPage, 1);

  const beyond = await runtime.invoke('explore.1.load', [2]);
  assert.deepEqual(beyond.comics, []);
  assert.equal(seen.length, 1);
});

test('详情：标题、封面去缩放参数、简介保留换行，目录按话号排好并翻页取全', async () => {
  const { runtime, seen } = setup({
    '^www\\.dongmanmanhua\\.cn/episodeList': html(fixture('detail.html')),
    '\\/list\\?title_no=\\d+&page=2': html(fixture('detail-page2.html')),
    '\\/list\\?title_no=\\d+&page=3': html('<html><body><ul id="_listUl"></ul></body></html>'),
  });
  const details = await runtime.invoke('comic.loadInfo', ['2786']);
  assert.equal(details.title, '去见妈妈的路上');
  assert.match(details.cover, /^https:\/\/cdn\.dongmanmanhua\.cn\/[^?]+\.jpg$/);
  assert.ok(details.description.split('\n').length >= 2, '简介里的换行保留');
  assert.deepEqual(details.authors, ['GOMYANG']);
  assert.deepEqual(details.tags['题材'], ['治愈']);
  assert.equal(details.score, 9.86);

  const numbers = details.chapters.map((chapter) => chapter.number);
  assert.deepEqual(numbers, numbers.slice().sort((a, b) => a - b), '按话号升序');
  assert.equal(new Set(numbers).size, numbers.length, '话号不重复');
  assert.ok(numbers.length > 4, '第二页的话也取到了');
  assert.match(details.chapters[0].id, /^https:\/\/www\.dongmanmanhua\.cn\/[A-Z]+\/[^/]+\/.+viewer\?title_no=2786&episode_no=\d+$/);
  assert.equal(seen[1].url.includes('page=2'), true);
});

test('图片：只取正文图，跳过底部的目录缩略图', async () => {
  const { runtime, seen } = setup({ 'viewer\\?title_no=2786&episode_no=\\d+': html(fixture('viewer.html')) });
  const pages = await runtime.invoke('comic.loadPages', [
    '2786',
    'https://www.dongmanmanhua.cn/HEALING/qujianmamadelushang/%E7%AC%AC10%E8%AF%9D/viewer?title_no=2786&episode_no=10',
  ]);
  assert.equal(pages.length, 3);
  assert.deepEqual(pages.map((page) => page.index), [0, 1, 2]);
  assert.match(pages[0].url, /^https:\/\/cdn\.dongmanmanhua\.cn\/\d+\.(?:jpg|png)\?x-oss-process=/);
  assert.ok(pages.every((page) => !page.url.includes('bg_transparency')), '占位图不要');
  assert.equal(seen.length, 1);
});

test('图片：没有正文图时报结构可能变了', async () => {
  const { runtime } = setup({ 'viewer\\?': html('<html><body><div id="_imageList"></div></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['1', 'https://www.dongmanmanhua.cn/A/b/c/viewer?title_no=1&episode_no=1']), /没有图片/);
});

test('页面 404 时抛解析错误', async () => {
  const { runtime } = setup();
  await assert.rejects(runtime.invoke('comic.loadInfo', ['999999']), /没有这个页面/);
});
