// 漫蛙内置源的测试：用接口的真实返回（裁剪过，成人向的标题和标签已替换或截短）喂给脚本。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) =>
  fs.readFileSync(new URL('./fixtures/manwaba/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/manwaba/main.js', import.meta.url), 'utf8');

const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });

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
    return json('{"code":404,"msg":"no route"}', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：探索页、分类、筛选项和域名设置', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '热门', '新作', '收藏最多']);
  const part = spec.category.parts[0];
  assert.equal(part.categories.length, part.categoryParams.length);
  assert.equal(part.categoryParams[part.categories.indexOf('恋爱')], 'romance');
  assert.deepEqual(spec.categoryComics.optionList.map((option) => option.label), ['排序', '状态']);
  assert.equal(spec.settings.domain.default, 'www.manwacs.cc');
});

test('列表：POST 到分类路径，页码和排序写在 JSON 里，id 从 url 里取', async () => {
  const { runtime, seen } = setup({ '^www\\.manwacs\\.cc/api/cate(/fantasy)?$': json(fixture('cate.json')) });
  const page = await runtime.invoke('explore.1.load', [2]);
  assert.equal(seen[0].method, 'POST');
  assert.equal(seen[0].url, 'https://www.manwacs.cc/api/cate');
  const body = JSON.parse(seen[0].body);
  assert.deepEqual(body.page, { page: 2, pageSize: 20 });
  assert.equal(body.sort, 3);
  assert.equal(body.comic.status, -1);
  assert.equal(page.maxPage, 54); // 1076 / 20
  assert.equal(page.comics[0].id, '968');
  assert.equal(page.comics[0].status, 'ongoing');
  assert.match(page.comics[0].cover, /^https:\/\//);
  assert.ok(page.comics[0].tags.length <= 6);

  await runtime.invoke('categoryComics.load', ['奇幻', 'fantasy', ['4', '1'], 1]);
  assert.equal(seen[1].url, 'https://www.manwacs.cc/api/cate/fantasy');
  const filtered = JSON.parse(seen[1].body);
  assert.equal(filtered.sort, 4);
  assert.equal(filtered.comic.status, 1);
});

test('换了域名：用设置里的域名；POST 遇到 301 手动跟过去', async () => {
  const { runtime, seen } = setup({
    '^old\\.example/api/cate$': { status: 301, headers: { location: 'https://new.example/api/cate' }, body: '' },
    '^new\\.example/api/cate$': json(fixture('cate.json')),
  });
  const page = await runtime.invoke('explore.0.load', [1], { config: { domain: ' https://old.example/ ' } });
  assert.deepEqual(seen.map((request) => request.url), ['https://old.example/api/cate', 'https://new.example/api/cate']);
  assert.equal(page.comics.length, 2);
});

test('返回的不是 JSON 时提示改域名', async () => {
  const { runtime } = setup({ 'api/cate$': { status: 200, headers: {}, body: '<html>parked</html>' } });
  await assert.rejects(runtime.invoke('explore.0.load', [1]), /源设置里修改/);
});

test('搜索：关键词、按总数算页数，空关键词不请求', async () => {
  const { runtime, seen } = setup({ 'api/search$': json(fixture('search.json')) });
  const page = await runtime.invoke('search.load', ['穿越', [], 1]);
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('keyword'), '穿越');
  assert.equal(params.get('type'), 'mh');
  assert.equal(page.maxPage, 99); // 1977 / 20
  assert.equal(page.comics[0].id, '3300');
  assert.equal(page.comics[0].title, '穿越西元3000后');
  assert.deepEqual(page.comics[0].tags, ['战争', '热血', '恋爱', '穿越']);

  await runtime.invoke('search.load', [' ', [], 1]);
  assert.equal(seen.length, 1);
});

test('详情：章节一次取全，话数从标题里取', async () => {
  const { runtime, seen } = setup({
    'api/comic/3300$': json(fixture('detail.json')),
    'api/comic/chapter$': json(fixture('chapters.json')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['3300']);
  assert.equal(details.title, '穿越西元3000后');
  assert.deepEqual(details.altTitles, ['穿越西元三千后']);
  assert.deepEqual(details.authors, ['小小作文', '飒漫画', '天平']);
  assert.equal(details.status, 'completed');
  assert.equal(details.url, 'https://www.manwacs.cc/comic/3300');
  assert.deepEqual(details.chapters.map((chapter) => chapter.number), [1, 2, 3]);
  assert.equal(details.chapters[0].id, '184990');
  assert.equal(details.chapters[0].title, '第1话 史上最倒霉穿越1');
  assert.equal(details.chapters[0].pageCount, 7);
  assert.equal(new URL(seen[1].url).searchParams.get('pageSize'), '500');
  assert.equal(seen.length, 2, '章节没超过 500 话时只请求一次');
});

test('详情：章节超过一次能取的数量时按总数再取一次', async () => {
  const chapters = JSON.parse(fixture('chapters.json'));
  const { runtime, seen } = setup({
    'api/comic/3300$': json(fixture('detail.json')),
    // 假装接口一次最多给 1 条：第一次只拿到 1 话，总数是 3。
    'api/comic/chapter$': (url) => {
      const size = Number(url.searchParams.get('pageSize'));
      const data = size === 500 ? chapters.data.slice(0, 1) : chapters.data;
      return json(JSON.stringify({ code: 200, data: data, pagination: { current: 1, size: size, total: 3 } }));
    },
  });
  const details = await runtime.invoke('comic.loadInfo', ['3300']);
  assert.equal(details.chapters.length, 3);
  assert.equal(new URL(seen[2].url).searchParams.get('pageSize'), '3');
});

test('图片：分页取完所有页', async () => {
  const images = JSON.parse(fixture('images.json'));
  const { runtime, seen } = setup({
    'api/comic/image/184990$': (url) => {
      const page = Number(url.searchParams.get('page'));
      const body = JSON.parse(JSON.stringify(images));
      body.data.pagination = { current_page: page, page_size: 200, total: 5, total_pages: 2 };
      body.data.images = page === 1 ? images.data.images : images.data.images.slice(0, 2).map((image, i) =>
        Object.assign({}, image, { url: image.url.replace(/\/\d+\.jpg$/, '/' + (3 + i) + '.jpg') }));
      return json(JSON.stringify(body));
    },
  });
  const pages = await runtime.invoke('comic.loadPages', ['3300', '184990']);
  assert.equal(pages.length, 5);
  assert.equal(pages[4].index, 4);
  assert.match(pages[4].url, /\/4\.jpg$/);
  assert.equal(new URL(seen[0].url).searchParams.get('page_size'), '200');
  assert.equal(seen.length, 2);
});

test('图片：没有图片时报错', async () => {
  const { runtime } = setup({
    'api/comic/image/1$': json('{"code":200,"data":{"images":[],"pagination":{"total":0,"total_pages":0}}}'),
  });
  await assert.rejects(runtime.invoke('comic.loadPages', ['9', '1']), /没有图片/);
});
