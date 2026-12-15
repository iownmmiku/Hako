// 动漫屋内置源的测试：样本按真实页面裁剪（列表卡片、目录容器、data-src 图片）。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) => fs.readFileSync(new URL('./fixtures/dm5/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/dm5/main.js', import.meta.url), 'utf8');

const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.host + url.pathname)) {
        return typeof reply === 'function' ? reply(url, request) : reply;
      }
    }
    return html('<html><body>404</body></html>', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：三栏探索，没有设置项', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '排行榜', '全部作品']);
  assert.equal(spec.settings, null);
});

test('列表：取书名、封面和最新话，翻页拼页码后缀', async () => {
  const { runtime, seen } = setup({ '/manhua-new/': html(fixture('list.html')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, 'nvgaozhongshengdexudurichang');
  assert.equal(page.comics[0].title, '女高中生的虚度日常');
  assert.equal(page.comics[0].cover, 'https://mhfm8yd.cdndm5.com/53/52469/20190912233928_180x240_24.jpg');
  assert.match(page.comics[0].description, /第1话/);

  await runtime.invoke('explore.0.load', [2]);
  assert.equal(new URL(seen[1].url).pathname, '/manhua-new/2/');
});

test('详情：标题去掉站名后缀，状态、题材、简介和目录都对', async () => {
  const { runtime } = setup({ '/manhua-dabaozhutian/': html(fixture('detail.html')) });
  const details = await runtime.invoke('comic.loadInfo', ['dabaozhutian']);
  assert.equal(details.title, '打爆诸天');
  assert.equal(details.status, 'completed');
  assert.deepEqual(details.tags['题材'], ['热血', '冒险']);
  assert.match(details.description, /穿越者高淼/);
  assert.deepEqual(details.chapters.map((chapter) => chapter.id), ['1212466', '1212469', '1343687']);
  assert.equal(details.chapters[0].title, '奇怪的穿越与任务小队登场');
  assert.equal(details.url, 'https://www.dm5.com/manhua-dabaozhutian/');
});

test('详情：推荐位的 /m 链接不算目录', async () => {
  const { runtime } = setup({ '/manhua-dabaozhutian/': html(fixture('detail.html')) });
  const details = await runtime.invoke('comic.loadInfo', ['dabaozhutian']);
  assert.ok(details.chapters.every((chapter) => chapter.id !== '999999'));
});

test('图片：取 data-src 里带 cid/key 的 CDN 地址并去重，登记这一话的 Referer', async () => {
  const { runtime, host } = setup({ '/m1212466/': html(fixture('chapter.html')) });
  const pages = await runtime.invoke('comic.loadPages', ['dabaozhutian', '1212466']);
  assert.equal(pages.length, 2);
  assert.equal(pages[0].index, 0);
  assert.match(pages[0].url, /cdndm5\.com\/.*\?cid=1212466&key=/);
  assert.ok(pages.every((page) => !page.url.includes('css99tel')));
  assert.deepEqual(host.imageHeaders.get('https://'), { referer: 'https://www.dm5.com/m1212466/' });
});

test('付费章节给出明确提示', async () => {
  const { runtime } = setup({ '/m1/': html('<html><body><p>需付费后阅读</p><script>var DM5_CHAPTERCOIN=49;</script></body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['a', '1']), /付费或登录/);
});

test('没有图也没有付费提示时按结构变化报错', async () => {
  const { runtime } = setup({ '/m2/': html('<html><body>空</body></html>') });
  await assert.rejects(runtime.invoke('comic.loadPages', ['a', '2']), /没有图片/);
});

test('搜索：最佳匹配排第一并去重，按分页栏判断还有没有下一页', async () => {
  const { runtime, seen } = setup({ '/search$': html(fixture('search.html')) });
  assert.ok(runtime.describe().search, '应声明搜索');
  const page = await runtime.invoke('search.load', ['海贼', [], 1]);
  assert.deepEqual(page.comics.map((comic) => comic.id), ['haizeiwang-onepiece', 'haizeichengyan']);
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
  const { runtime, seen } = setup({ '/search$': html(fixture('search.html')) });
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
