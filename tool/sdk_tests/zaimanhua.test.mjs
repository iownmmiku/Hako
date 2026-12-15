// 再漫画内置源的测试：用接口的真实返回（裁剪过）喂给脚本，检查映射和请求参数。
// 运行：node --test tool/sdk_tests
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (name) =>
  fs.readFileSync(new URL('./fixtures/zaimanhua/' + name, import.meta.url), 'utf8');
const script = fs.readFileSync(new URL('../../assets/sources/zaimanhua/main.js', import.meta.url), 'utf8');

const json = (body, status = 200) => ({ status, headers: { 'content-type': 'application/json' }, body });

function setup(routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    seen.push(request);
    const url = new URL(request.url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.pathname)) return typeof reply === 'function' ? reply(url) : reply;
    }
    return json('404 page not found', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(script);
  return { runtime, seen, host };
}

test('describe：探索页、题材分类、筛选项和排行', () => {
  const { runtime } = setup();
  const spec = runtime.describe();
  assert.deepEqual(spec.explore.map((part) => part.title), ['最近更新', '日榜', '周榜', '月榜']);
  const themes = spec.category.parts[0];
  assert.equal(themes.categories.length, themes.categoryParams.length);
  assert.equal(themes.categoryParams[themes.categories.indexOf('仙侠')], '7900');
  assert.equal(new Set(themes.categoryParams).size, themes.categoryParams.length, '题材 id 不能重复');
  assert.deepEqual(spec.categoryComics.optionList.map((option) => option.label), ['排序', '读者', '进度', '地区']);
  assert.ok(spec.categoryComics.ranking);
  assert.equal(spec.search.hasLoad, true);
  assert.equal(spec.comic.resolvePage, true);
});

test('最近更新：用 comic_id 作 id，题材拆开，不给总页数', async () => {
  const { runtime, seen } = setup({ '^/app/v1/comic/update/list/0/2$': json(fixture('update.json')) });
  const page = await runtime.invoke('explore.0.load', [2]);
  assert.equal(new URL(seen[0].url).host, 'v4api.zaimanhua.com');
  assert.equal(page.maxPage, undefined);
  assert.equal(page.comics.length, 2);
  const first = page.comics[0];
  assert.equal(first.id, '84011');
  assert.equal(first.title, '快住手！不然我就要喜欢上你了啊');
  assert.deepEqual(first.tags, ['爱情', '校园']);
  assert.equal(first.status, 'ongoing');
  assert.match(first.cover, /^https:\/\/images\.zaimanhua\.com\//);
  assert.equal(first.description, '更新至 第75话');
});

test('排行：按时间段请求，最多 10 页', async () => {
  const { runtime, seen } = setup({ '/comic/rank/list$': json(fixture('rank.json')) });
  const page = await runtime.invoke('explore.2.load', [3]);
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('by_time'), '1');
  assert.equal(params.get('rank_type'), '0');
  assert.equal(params.get('page'), '3');
  assert.equal(page.maxPage, 10);
  assert.equal(page.comics[0].id, '89769');

  const ranking = await runtime.invoke('categoryComics.ranking.load', ['3', 1]);
  assert.equal(new URL(seen[1].url).searchParams.get('by_time'), '3');
  assert.equal(ranking.comics.length, 2);

  const beyond = await runtime.invoke('explore.1.load', [11]);
  assert.deepEqual(beyond.comics, []);
  assert.equal(seen.length, 2, '超出页数时不再请求');
});

test('分类筛选：题材和各个筛选项按顺序传给接口，按总数算页数', async () => {
  const { runtime, seen } = setup({ '/comic/filter/list$': json(fixture('filter.json')) });
  const page = await runtime.invoke('categoryComics.load', ['冒险', '4', ['2', '3262', '2310', '2304'], 2]);
  const params = new URL(seen[0].url).searchParams;
  assert.equal(params.get('theme'), '4');
  assert.equal(params.get('sortType'), '2');
  assert.equal(params.get('cate'), '3262');
  assert.equal(params.get('status'), '2310');
  assert.equal(params.get('zone'), '2304');
  assert.equal(params.get('page'), '2');
  assert.equal(page.maxPage, 75); // 1486 / 20
  assert.equal(page.comics[0].title, '人人都会魔法的世界');
  assert.equal(page.comics[0].id, '86003');

  // 没带 param 时按分类名找题材，筛选项缺省用“全部”。
  await runtime.invoke('categoryComics.load', ['仙侠', null, [], 1]);
  const fallback = new URL(seen[1].url).searchParams;
  assert.equal(fallback.get('theme'), '7900');
  assert.equal(fallback.get('cate'), '0');
  assert.equal(fallback.get('sortType'), '1');
});

test('搜索：关键词编码，空关键词不发请求', async () => {
  const { runtime, seen } = setup({ '/search/index$': json(fixture('search.json')) });
  const page = await runtime.invoke('search.load', [' 大师兄 ', [], 1]);
  assert.equal(new URL(seen[0].url).searchParams.get('keyword'), '大师兄');
  assert.equal(page.comics[0].id, '20844');
  assert.deepEqual(page.comics[0].tags, ['搞笑', '仙侠', '颜艺']);
  assert.equal(page.maxPage, 173); // 3449 / 20

  const empty = await runtime.invoke('search.load', ['  ', [], 1]);
  assert.deepEqual(empty.comics, []);
  assert.equal(seen.length, 1);
});

test('详情：章节按旧到新排，标题补“第”，作者、题材、状态和网页地址', async () => {
  const { runtime } = setup({ '/comic/detail/20844$': json(fixture('detail.json')) });
  const details = await runtime.invoke('comic.loadInfo', ['20844']);
  assert.equal(details.title, '我家大师兄脑子有坑');
  assert.deepEqual(details.altTitles, ['我的大师兄脑袋有坑']);
  assert.deepEqual(details.authors, ['剧象漫画']);
  assert.deepEqual(details.tags, { '题材': ['颜艺', '搞笑', '仙侠'] });
  assert.equal(details.status, 'ongoing');
  assert.equal(details.url, 'https://manhua.zaimanhua.com/details/20844');
  assert.equal(details.updatedAt, 1536829243);
  const ids = details.chapters.map((chapter) => chapter.id);
  assert.deepEqual(ids, ['77288', '77289', '77290']);
  assert.equal(details.chapters[2].title, '第307话');
  assert.equal(details.chapters[2].number, 307);
  assert.equal(details.chapters[2].volume, undefined, '只有一组时不标分组');
});

test('详情：多个分组时标出分组，锁定的章节标“需登录”，找不到时报错', async () => {
  const raw = JSON.parse(fixture('detail.json'));
  raw.data.data.chapters.push({
    title: '单行本',
    data: [{ chapter_id: 9001, chapter_title: '第01卷', chapter_name: '', updatetime: 1, canRead: false }],
  });
  const { runtime } = setup({
    '/comic/detail/20844$': json(JSON.stringify(raw)),
    '/comic/detail/404$': json('{"errno":0,"errmsg":"","data":{"data":null}}'),
  });
  const details = await runtime.invoke('comic.loadInfo', ['20844']);
  const last = details.chapters[details.chapters.length - 1];
  assert.equal(last.volume, '单行本');
  assert.equal(last.title, '第01卷（需登录）');
  assert.equal(last.number, undefined);
  assert.equal(details.chapters[0].volume, '连载');

  await assert.rejects(runtime.invoke('comic.loadInfo', ['404']), /找不到这部作品/);
});

test('接口返回 errno 时用它的提示', async () => {
  const { runtime } = setup({ '/comic/detail/1$': json('{"errno":1,"errmsg":"漫画不存在","data":null}') });
  await assert.rejects(runtime.invoke('comic.loadInfo', ['1']), /漫画不存在/);
});

test('图片：默认高清，可切标准；签名过期后重新取', async () => {
  let hits = 0;
  const { runtime } = setup({
    '/comic/chapter/20844/77290$': () => {
      hits++;
      const raw = JSON.parse(fixture('chapter.json'));
      raw.data.data.page_url = ['https://images.zaimanhua.com/normal/1.jpg', 'https://images.zaimanhua.com/normal/2.jpg'];
      return json(JSON.stringify(raw));
    },
  });
  const pages = await runtime.invoke('comic.loadPages', ['20844', '77290']);
  assert.equal(pages.length, 2);
  assert.match(pages[0].url, /chapterpic%2F2983%2F102476%2F1\.jpg\?sign=/);
  assert.equal(pages[1].index, 1);

  const normal = await runtime.invoke('comic.loadPages', ['20844', '77290'], { config: { quality: 'normal' } });
  assert.equal(normal[0].url, 'https://images.zaimanhua.com/normal/1.jpg');

  const fresh = await runtime.invoke('comic.resolvePage', ['20844', '77290', pages[1]]);
  assert.equal(fresh.url, pages[1].url);
  const before = hits;
  const stale = Object.assign({}, pages[1], { extra: { fetchedAt: Date.now() - 31 * 60 * 1000 } });
  const refreshed = await runtime.invoke('comic.resolvePage', ['20844', '77290', stale]);
  assert.equal(hits, before + 1);
  assert.equal(refreshed.index, 1);
  assert.match(refreshed.url, /2\.jpg\?sign=/);
});

test('图片：需要登录的章节给出明确提示', async () => {
  const { runtime } = setup({
    '/comic/chapter/1/2$': json('{"errno":0,"errmsg":"","data":{"data":{"chapter_id":2,"canRead":false,"page_url":[]}}}'),
  });
  await assert.rejects(runtime.invoke('comic.loadPages', ['1', '2']), /需要登录再漫画账号/);
});
