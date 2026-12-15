// 极速漫画内置源的测试：样本按真实页面裁剪，chapterfun 的响应是线上原样保存的。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/kkk/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/kkk/main.js', import.meta.url), 'utf8');

const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });
const text = (body, status = 200) => ({ status, headers: { 'content-type': 'text/plain; charset=utf-8' }, body });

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

// chapterfun 一次给两页，第三页再给剩下的一页；第一页是线上原样响应，尾页造一段明文（源也认）。
const firstBatch = fixture('chapterfun.txt');
const tailBatch =
  'function dm5imagefun(){var cid=1015678;var key=\'0f0f0f0f\';' +
  'var pix="https://manhua1034-61-174-50-99.cdndm5.com/61/60232/1015678";' +
  'var pvalue=["/3_1526.jpg"];return pvalue}var d;d=dm5imagefun();';

test('describe：三栏探索', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '排行榜', '全部作品']);
  assert.equal(spec.settings, null);
});

test('列表：书名、封面、最新话，翻页拼页码后缀，重复条目只留一条', async () => {
  const { runtime, seen } = setup({ '/manhua-new/': html(fixture('list.html')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, '60232');
  assert.equal(page.comics[0].title, '女子高中生的无聊日常');
  assert.equal(page.comics[0].cover, 'https://mhfm8yd.cdndm5.com/61/60232/20200531164520_180x240_77.jpg');
  assert.match(page.comics[0].description, /第13话/);

  await runtime.invoke('explore.0.load', [2]);
  assert.equal(new URL(seen[1].url).pathname, '/manhua-new/2/');
});

test('详情：标题去站名后缀，状态、题材、简介、目录都对，id 带序号', async () => {
  const { runtime } = setup({ '/manhua60232/': html(fixture('detail.html')) });
  const details = await runtime.invoke('comic.loadInfo', ['60232']);
  assert.equal(details.title, '女子高中生的无聊日常');
  assert.equal(details.status, 'ongoing');
  assert.deepEqual(details.tags['题材'], ['校园', '搞笑']);
  assert.match(details.description, /女子高中生们的无聊日常/);
  assert.deepEqual(details.chapters.map((chapter) => chapter.id), ['1-1015678', '2-1015679', '13-1028880']);
  assert.equal(details.chapters[0].number, 1);
  assert.equal(details.chapters[2].title, '女子高中生的无聊日常 第13话');
  assert.ok(details.chapters.every((chapter) => chapter.id !== '1-999999'), '推荐位不算目录');
});

test('图片：话页签名 + chapterfun 解包，拼出 pix+文件名+cid&key', async () => {
  const { runtime, seen, host } = setup({
    '/ch1-1015678/': html(fixture('chapter.html')),
    '/chapterfun.ashx': (url) => {
      const page = Number(url.searchParams.get('page'));
      if (page <= 1) return text(firstBatch);
      return text(tailBatch);
    },
  });
  const pages = await runtime.invoke('comic.loadPages', ['60232', '1-1015678']);
  assert.equal(pages.length, 3);
  assert.deepEqual(pages.map((page) => page.index), [0, 1, 2]);
  assert.match(pages[0].url, /^https:\/\/manhua1034-.*cdndm5\.com\/61\/60232\/1015678\/1_4133\.jpg\?cid=1015678&key=[0-9a-f]+$/);
  assert.match(pages[2].url, /\/3_1526\.jpg\?cid=1015678/);
  const fun = seen.filter((request) => request.url.includes('/chapterfun.ashx'));
  assert.equal(fun.length, 2, '两页一批，翻到第 3 页就停');
  const params = new URL(fun[0].url).searchParams;
  assert.equal(params.get('cid'), '1015678');
  assert.equal(params.get('_mid'), '60232');
  assert.equal(params.get('_sign'), '9f886842863a41967616b54b2895a78b');
  assert.equal(params.get('gtk'), '6');
  assert.deepEqual(host.imageHeaders.get('https://'), { referer: 'https://www.1kkk.com/ch1-1015678/' });
});

test('付费章节直接给出提示，不去请求 chapterfun', async () => {
  const paid = fixture('chapter.html').replace('DM5_IMAGE_COUNT=3', 'DM5_IMAGE_COUNT=3').replace('<body>', '<body><script>var DM5_CHAPTERCOIN=49;</script>');
  const { runtime, seen } = setup({ '/ch1-1015678/': html(paid) });
  await assert.rejects(runtime.invoke('comic.loadPages', ['60232', '1-1015678']), /付费或登录/);
  assert.ok(seen.every((request) => !request.url.includes('/chapterfun.ashx')));
});

test('话页缺少签名参数时按结构变化报错', async () => {
  const { runtime } = setup({ '/ch1-1015678/': html('<html><body>空</body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['60232', '1-1015678']), /取图参数/);
});

test('只给了 cid 的老数据会回到详情页反查序号', async () => {
  const { runtime, seen } = setup({
    '/manhua60232/': html(fixture('detail.html')),
    '/ch2-1015679/': html(fixture('chapter.html').replace('DM5_CID=1015678', 'DM5_CID=1015679')),
    '/chapterfun.ashx': text(firstBatch),
  });
  const pages = await runtime.invoke('comic.loadPages', ['60232', '1015679']);
  assert.ok(pages.length >= 1);
  assert.equal(seen[0].url, 'https://www.1kkk.com/ch1015679/', '先按原 id 试一次');
  assert.ok(seen.some((request) => request.url.endsWith('/manhua60232/')));
  assert.ok(seen.some((request) => request.url.endsWith('/ch2-1015679/')));
});

test('搜索：最佳匹配排第一并去重，按分页栏判断还有没有下一页', async () => {
  const { runtime, seen } = setup({ '/search\\?': html(fixture('search.html')) });
  assert.ok(runtime.describe().search, '应声明搜索');
  const page = await runtime.invoke('search.load', ['海贼', [], 1]);
  assert.deepEqual(page.comics.map((comic) => comic.id), ['432', '16932']);
  assert.equal(page.comics[0].title, '海贼王');
  assert.equal(page.comics[0].cover, 'https://mhfm5yd.cdndm5.com/1/432/20190719155618_180x240_21.jpeg');
  assert.equal(page.maxPage, undefined);
  const url = new URL(seen[0].url);
  assert.equal(url.pathname, '/search');
  assert.equal(url.searchParams.get('title'), '海贼');
  assert.equal(url.searchParams.get('language'), '1');
  assert.equal(url.searchParams.get('page'), '1');
  // 同一份页面当第 2 页：分页栏里没有第 3 页，到此为止。
  const last = await runtime.invoke('search.load', ['海贼', [], 2]);
  assert.equal(last.maxPage, 2);
});

test('搜索：站点给的「相近结果」和关键词毫不相关时当作没搜到，空关键词不发请求', async () => {
  const { runtime, seen } = setup({ '/search\\?': html(fixture('search.html')) });
  const none = await runtime.invoke('search.load', ['zzqqxxhako', [], 1]);
  assert.deepEqual(none.comics, []);
  assert.equal(none.maxPage, 1);
  // 英文按整词比：one piece 里的 piece 不会把「海贼王」这种中文标题留下。
  const english = await runtime.invoke('search.load', ['one piece', [], 1]);
  assert.deepEqual(english.comics, []);
  const blank = await runtime.invoke('search.load', ['  ', [], 1]);
  assert.deepEqual(blank, { comics: [], maxPage: 1 });
  assert.equal(seen.length, 2);
});
