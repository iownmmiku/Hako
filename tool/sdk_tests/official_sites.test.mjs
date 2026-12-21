// 快看、漫客栈、看漫画、Tapas、GanGan Online、The Duck 六个内置源的测试。
// 样本按 2026-12 的真实响应裁剪，只保留脚本会读的字段；标题和地址换成了示例。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const json = (value, status = 200) => ({
  status,
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify(value),
});
const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });

/** 加载内置源 [id]。[routes] 的键是匹配「域名 + 路径 + 查询」的正则，值是响应或 (url) => 响应。 */
function setup(id, routes = {}) {
  const seen = [];
  const host = createFakeHost((request) => {
    const url = new URL(request.url);
    seen.push(url);
    for (const [pattern, reply] of Object.entries(routes)) {
      if (new RegExp(pattern).test(url.host + url.pathname + url.search)) {
        return typeof reply === 'function' ? reply(url) : reply;
      }
    }
    return html('没有这个页面', 404);
  });
  const runtime = createRuntime(host.bridge);
  runtime.loadSource(fs.readFileSync(new URL('../../assets/sources/' + id + '/main.js', import.meta.url), 'utf8'));
  return { runtime, seen };
}

/** 源按 Date.now 判断图片地址是否过期。把上下文里的时钟往后拨。 */
function skipTime(runtime, ms) {
  runtime.eval('(() => { const now = Date.now; Date.now = () => now() + ' + ms + '; })()');
}

for (const id of ['kuaikan', 'mkzhan', 'kanman', 'tapas', 'ganganonline', 'theduck']) {
  test(id + '：空关键词不发请求，清单和脚本能对上', async () => {
    const { runtime, seen } = setup(id);
    assert.ok(runtime.describe().explore.length >= 2);
    const page = await runtime.invoke('search.load', ['  ', [], 1]);
    assert.deepEqual(page.comics, []);
    assert.equal(seen.length, 0);
    const manifest = JSON.parse(
      fs.readFileSync(new URL('../../assets/sources/' + id + '/manifest.json', import.meta.url), 'utf8'),
    );
    assert.equal(manifest.id, id);
    assert.equal(manifest.nsfw, false);
  });
}

// ─────────────── 快看 ───────────────

const nuxt = (script) => html('<html><script>window.__NUXT__=' + script + ';</script><p>后面的内容</p></html>');

const KUAIKAN_TOPIC = nuxt(
  '(function(a,b,c,d,e){c[0]="古风";c[1]="热血";d.nickname="作者 \\"甲\\"";' +
    'return {layout:"default",data:[{other:a},{res:{code:200,data:{topic_info:{id:7,title:"示例\\u002F漫画",' +
    'vertical_image_url:"https:\\u002F\\u002Fimg\\u002Fv.webp",description:"有 } 和 { 的简介",score:-1.5,empty:void 0,' +
    'tags:c,user:d,comics:[{id:11,title:"第1话 开始",is_pay_comic:a,need_vip:a,locked:a,is_free:b},' +
    '{id:12,title:e,is_pay_comic:b,need_vip:a,locked:b,is_free:a}]}}}}],error:null}}' +
    '(false,true,Array(2),{},"第2.5话 付费"))',
);

test('快看：详情按字面量解析 __NUXT__，付费话标出来并指向官网', async () => {
  const { runtime } = setup('kuaikan', { '/web/topic/7/': KUAIKAN_TOPIC });
  const info = await runtime.invoke('comic.loadInfo', ['7']);
  assert.equal(info.title, '示例/漫画');
  assert.equal(info.cover, 'https://img/v.webp');
  assert.equal(info.description, '有 } 和 { 的简介');
  assert.deepEqual(info.authors, ['作者 "甲"']);
  assert.deepEqual(info.tags, { 题材: ['古风', '热血'] });
  assert.deepEqual(info.chapters, [
    { id: '11', title: '第1话 开始', number: 1 },
    {
      id: '12',
      title: '[付费] 第2.5话 付费',
      number: 2.5,
      externalUrl: 'https://www.kuaikanmanhua.com/web/comic/12/',
    },
  ]);
});

test('快看：页面里的脚本只当数据读，出现函数调用就报错，不会执行', async () => {
  const { runtime } = setup('kuaikan', {
    '/web/topic/': nuxt('(function(a){return {data:[{topic_info:{title:hacked(a)}}]}}(globalThis.pwned=1))'),
  });
  await assert.rejects(runtime.invoke('comic.loadInfo', ['7']), /解析失败/);
  assert.equal(runtime.eval('typeof globalThis.pwned'), 'undefined');

  const { runtime: empty } = setup('kuaikan', { '/web/topic/': html('<html>维护中</html>') });
  await assert.rejects(empty.invoke('comic.loadInfo', ['7']), /没有数据/);
});

test('快看：正文图带签名，过期后重新取；付费话不取图', async () => {
  let version = 0;
  const { runtime, seen } = setup('kuaikan', {
    '/web/comic/11/': () => {
      version++;
      return nuxt(
        '(function(a){return {data:[{res:{data:{comic_info:{locked:a,comic_images:[' +
          '{url:"https://img/1.jpg?sign=' + version + '"},{url:"https://img/2.jpg?sign=' + version + '"}]}}}}]}}(false))',
      );
    },
    '/web/comic/12/': nuxt('{data:[{res:{data:{comic_info:{locked:true,comic_images:[{url:"https://img/x.jpg"}]}}}}]}'),
  });
  const pages = await runtime.invoke('comic.loadPages', ['7', '11']);
  assert.deepEqual(pages.map((page) => page.url), ['https://img/1.jpg?sign=1', 'https://img/2.jpg?sign=1']);
  assert.equal((await runtime.invoke('comic.resolvePage', ['7', '11', pages[1]])).url, pages[1].url);
  assert.equal(seen.length, 1);
  skipTime(runtime, 21 * 60 * 1000);
  assert.equal((await runtime.invoke('comic.resolvePage', ['7', '11', pages[1]])).url, 'https://img/2.jpg?sign=2');
  await assert.rejects(runtime.invoke('comic.loadPages', ['7', '12']), /付费/);
});

test('快看：筛选和搜索的参数、总页数', async () => {
  const { runtime, seen } = setup('kuaikan', {
    '/search/mini/topic/multi_filter': json({
      code: 200,
      total: 41,
      hits: { topicMessageList: [{ id: 7, title: '示例 ', author_name: '甲', category: ['恋爱'], latest_comic_title: '第9话' }] },
    }),
    '/v1/search/topic': json({
      code: 200,
      data: { total: 43, hit: [{ id: 8, title: '搜到的', vertical_image_url: 'https://img/8.webp', user: { nickname: '乙' } }] },
    }),
  });
  const list = await runtime.invoke('categoryComics.load', ['恋爱', '20', ['3', '2', '1'], 2]);
  const query = seen[0].searchParams;
  assert.deepEqual(
    ['tag_id', 'sort', 'update_status', 'pay_status', 'page'].map((key) => query.get(key)),
    ['20', '3', '2', '1', '2'],
  );
  assert.equal(list.maxPage, 3);
  assert.deepEqual(list.comics[0], { id: '7', title: '示例', subtitle: '甲', tags: ['恋爱'], description: '更新至 第9话' });

  const found = await runtime.invoke('search.load', ['斗', [], 3]);
  assert.equal(seen[1].searchParams.get('since'), '40');
  assert.equal(found.maxPage, 3);
  assert.equal(found.comics[0].subtitle, '乙');
});

// ─────────────── 漫客栈 ───────────────

const MKZ_ITEM = {
  comic_id: '9', title: '示例', cover: 'http://oss.mkzcdn.com/a.jpg', finish: '2', theme_id: '5,8,99',
  author_title: '甲', chapter_title: '第3话',
};

test('漫客栈：列表换成 https、翻译题材，199 当作没有结果', async () => {
  const { runtime, seen } = setup('mkzhan', {
    '/search/filter/': json({ code: '200', data: { count: '41', list: [MKZ_ITEM] } }),
    '/search/keyword/': json({ code: '199', message: '搜索结果为空' }),
  });
  const free = await runtime.invoke('explore.0.load', [2]);
  assert.equal(seen[0].searchParams.get('is_free'), '1');
  assert.equal(seen[0].searchParams.get('page_num'), '2');
  assert.equal(free.maxPage, 3);
  assert.deepEqual(free.comics[0], {
    id: '9', title: '示例', subtitle: '甲', cover: 'https://oss.mkzcdn.com/a.jpg', tags: ['冒险', '热血'],
    status: 'completed', description: '更新至 第3话',
  });
  assert.deepEqual(await runtime.invoke('search.load', ['没有', [], 1]), { comics: [], maxPage: 1 });
});

test('漫客栈：付费话指向官网，接口要求登录时给出明确提示', async () => {
  const { runtime } = setup('mkzhan', {
    '/comic/info/': json({ code: '200', data: { title: '示例', theme_id: '8', finish: '1', content: '简介' } }),
    '/chapter/v1/': json({
      code: '200',
      data: [
        { chapter_id: '1', number: '1', title: '第1话 开始', is_vip: '0', price: '0', start_time: '1495358520' },
        { chapter_id: '2', number: '2', title: '第1话2 后半', is_vip: '1', price: '0', start_time: '0' },
        { chapter_id: '3', number: '3', title: '番外', is_vip: '0', price: '49', start_time: '0' },
      ],
    }),
    'chapter_id=1&': json({ code: '200', data: { page: [{ image: 'http://content.mkzcdn.com/1.jpg!p?auth_key=1' }] } }),
    'chapter_id=3&': json({ code: '302', message: '用户未登录' }),
  });
  const info = await runtime.invoke('comic.loadInfo', ['9']);
  assert.equal(info.status, 'ongoing');
  assert.deepEqual(info.chapters.map((item) => [item.title, item.number ?? null, item.externalUrl ?? null]), [
    ['第1话 开始', 1, null],
    ['[付费] 第1话2 后半', 1, 'https://www.mkzhan.com/9/2.html'],
    ['[付费] 番外', null, 'https://www.mkzhan.com/9/3.html'],
  ]);
  assert.equal(info.chapters[0].publishedAt, 1495358520000);
  const pages = await runtime.invoke('comic.loadPages', ['9', '1']);
  assert.equal(pages[0].url, 'https://content.mkzcdn.com/1.jpg!p?auth_key=1');
  await assert.rejects(runtime.invoke('comic.loadPages', ['9', '3']), /付费或登录/);
});

// ─────────────── 看漫画 ───────────────

const KANMAN_LIST = json({
  status: 0,
  data: [
    { comic_id: 1, comic_name: '人气高', renqi: 900, update_time: '2026-01-01T00:00:00Z', comic_status: 1, PinYin_name: 'renqigao', cartoon_author_list_name: '甲', sort_typelist: 'rexue,热血', cartoon_type_list_name: 'rexue,热血|lianzai,连载' },
    { comic_id: 2, comic_name: '刚更新', renqi: 100, update_time: '2026-12-01T00:00:00Z', comic_status: 2, PinYin_name: 'ganggengxin', cartoon_author_list_name: '乙', sort_typelist: 'lianai,恋爱', cartoon_type_list_name: 'lianai,恋爱', latest_cartoon_topic_name: '第9话' },
  ],
});

test('看漫画：作品表只取一次，在本地排序、筛选和搜索', async () => {
  const { runtime, seen } = setup('kanman', { '/api/getComicList/': KANMAN_LIST });
  const ids = (page) => page.comics.map((item) => item.id);
  assert.deepEqual(ids(await runtime.invoke('explore.0.load', [1])), ['1', '2']);
  assert.deepEqual(ids(await runtime.invoke('explore.1.load', [1])), ['2', '1']);
  assert.deepEqual(ids(await runtime.invoke('categoryComics.load', ['恋爱', 'lianai', ['hot', '0'], 1])), ['2']);
  assert.deepEqual(ids(await runtime.invoke('categoryComics.load', ['恋爱', 'lianai', ['hot', '1'], 1])), []);
  assert.deepEqual(ids(await runtime.invoke('search.load', ['RENQI', [], 1])), ['1']);
  assert.deepEqual(ids(await runtime.invoke('search.load', ['乙', [], 1])), ['2']);
  assert.equal(seen.length, 1);
});

test('看漫画：付费话的数据里带着图片地址，也不取', async () => {
  const chapter = (price) => json({
    status: 0,
    data: { current_chapter: { price: price, chapter_img_list: ['https://img/1.webp?auth_key=1'] } },
  });
  const { runtime } = setup('kanman', {
    '/api/getcomicinfo_body/': json({
      status: 0,
      data: {
        comic_name: '示例', comic_author: '甲', comic_status: 1, comic_type: { rexue: '热血' },
        comic_chapter: [
          { chapter_newid: 'b', chapter_name: '第2话', price: 49, islock: 0, create_date: 1693526400 },
          { chapter_newid: 'a', chapter_name: '第1话 开始', price: 0, islock: 0, create_date: 1578044994 },
        ],
      },
    }),
    'chapter_newid=a': chapter(0),
    'chapter_newid=b': chapter(49),
    'chapter_newid=c': chapter(undefined),
  });
  const info = await runtime.invoke('comic.loadInfo', ['5']);
  assert.deepEqual(info.chapters.map((item) => [item.id, item.title, item.externalUrl ?? null]), [
    ['a', '第1话 开始', null],
    ['b', '[付费] 第2话', 'https://www.kanman.com/5/b.html'],
  ]);
  assert.equal((await runtime.invoke('comic.loadPages', ['5', 'a']))[0].url, 'https://img/1.webp?auth_key=1');
  await assert.rejects(runtime.invoke('comic.loadPages', ['5', 'b']), /付费/);
  // 接口不再给价格时宁可不放行。
  await assert.rejects(runtime.invoke('comic.loadPages', ['5', 'c']), /付费/);
});

// ─────────────── Tapas ───────────────

const tapasEpisode = (id, extra = '', overlay = '') =>
  '<li class="episode-list__item"><a class="episode-item ' + extra + '" href="/episode/' + id + '" data-scene-number="' + id +
  '" data-is-wait-or-pay="false"><div class="thumb-overlay ' + overlay + '"></div>' +
  '<p class="title"><span class="title__body">Ep &amp; ' + id + '</span></p></a></li>';

test('Tapas：目录按总话数并行取完，锁定和提前看的话指向官网', async () => {
  const { runtime, seen } = setup('tapas', {
    '/series/5/info': html(
      '<meta property="og:image" content="https://us-a.tapas.io/c.jpg"/><p class="title">Sample</p>' +
        '<a class="creator__item x" href="/a">Alice</a><a class="genre-btn y" href="#">BL</a><a class="genre-btn y" href="#">BL</a>' +
        '<span class="description__body">It&rsquo;s fine</span>',
    ),
    '/series/5/episodes': (url) => {
      const page = Number(url.searchParams.get('page'));
      const bodies = {
        1: tapasEpisode(1) + tapasEpisode(2),
        2: tapasEpisode(2) + tapasEpisode(3, '', 'thumb-overlay--locked'),
        3: tapasEpisode(4, 'js-early-access'),
      };
      return json({ code: 200, data: { pagination: { has_next: page < 3, total: 5, limit: 2 }, body: bodies[page] } });
    },
  });
  const info = await runtime.invoke('comic.loadInfo', ['5']);
  assert.equal(info.description, 'It’s fine');
  assert.deepEqual(info.tags, { Genre: ['BL'] });
  assert.deepEqual(info.chapters.map((item) => [item.id, item.title, !!item.externalUrl]), [
    ['1', 'Ep & 1', false],
    ['2', 'Ep & 2', false],
    ['3', '[付费] Ep & 3', true],
    ['4', '[付费] Ep & 4', true],
  ]);
  assert.equal(seen.length, 4);
});

test('Tapas：列表跳过 mature 作品，封面补扩展名；正文取带令牌的大图', async () => {
  const { runtime, seen } = setup('tapas', {
    'story-api\\.tapas\\.io': json({
      data: {
        items: [
          { seriesId: 1, title: 'Ok', mature: false, authorList: ['A'], genreList: [{ value: 'Drama' }], assetProperty: { bookCoverImage: { path: 'https://story-a.tapas.io/x' } } },
          { seriesId: 2, title: 'Hidden', mature: true },
        ],
      },
      meta: { pagination: { totalCount: 60 } },
    }),
    '/search': html(
      '<li class="search-item-wrap"><a data-series-id="3" href="/series/x"><img src="https://us-a.tapas.io/m.png"></a>' +
        '<p class="title force mbx"><a><strong>Cat</strong> 1 &amp; 2</a></p><p class="sub-title"><span>by</span> <a href="/p">P</a></p></li>' +
        '<li class="search-item-wrap"><a data-series-id="4"></a><p class="title">M</p><i class="ico sp-ico-mature-s"></i></li>',
    ),
    '/episode/9': html(
      '<img class="content__img js-lazy" src="data:image/gif;base64,AA==" data-src="https://us-a.tapas.io/c/1.png?t=1&amp;version=v4">' +
        '<img class="thumb" src="https://us-a.tapas.io/no.png">',
    ),
    '/episode/8': html('<p>locked</p>'),
  });
  const list = await runtime.invoke('explore.0.load', [1]);
  assert.equal(seen[0].searchParams.get('page'), '0');
  assert.equal(list.maxPage, 3);
  assert.deepEqual(list.comics.map((item) => [item.id, item.cover]), [['1', 'https://story-a.tapas.io/x.webp']]);
  const found = await runtime.invoke('search.load', ['cat', [], 1]);
  assert.deepEqual(found, {
    comics: [{ id: '3', title: 'Cat 1 & 2', subtitle: 'P', cover: 'https://us-a.tapas.io/m.png' }],
    maxPage: 1,
  });
  const pages = await runtime.invoke('comic.loadPages', ['5', '9']);
  assert.deepEqual(pages.map((page) => page.url), ['https://us-a.tapas.io/c/1.png?t=1&version=v4']);
  await assert.rejects(runtime.invoke('comic.loadPages', ['5', '8']), /登录或付费/);
});

// ─────────────── GanGan Online ───────────────

const next = (data) => html(
  '<script id="__NEXT_DATA__" type="application/json">' + JSON.stringify({ props: { pageProps: { data: data } } }) + '</script>',
);

test('GanGan Online：本地搜索不分全半角，去重并只取一次作品表', async () => {
  const { runtime, seen } = setup('ganganonline', {
    '/search$': next({
      sections: [
        { titleLinks: [{ titleId: 1, name: 'ＡＢＣ 物語', author: '甲\n乙', imageUrl: '/secure/1.webp?hash=x' }, { titleId: 2, name: '別の作品' }] },
        { titleLinks: [{ titleId: 1, name: 'ＡＢＣ 物語' }] },
      ],
    }),
  });
  const found = await runtime.invoke('search.load', ['abc物', [], 1]);
  assert.deepEqual(found, {
    comics: [{ id: '1', title: 'ＡＢＣ 物語', subtitle: '甲 乙', cover: 'https://www.ganganonline.com/secure/1.webp?hash=x' }],
    maxPage: 1,
  });
  assert.equal((await runtime.invoke('explore.1.load', [1])).comics.length, 2);
  assert.equal(seen.length, 1);
});

test('GanGan Online：App 限定的话指向官网，预告不列，过期的话提示去 App', async () => {
  const { runtime } = setup('ganganonline', {
    '/title/5/chapter/31$': next({ pages: [{ image: { imageUrl: '/secure/p1.webp?hash=a' } }, { linkImage: {} }] }),
    // 不在公开期的章节会跳回作品页。
    '/title/5': next({
      default: {
        titleName: '示例', author: '甲', imageUrl: '/c.webp',
        chapters: [
          { id: 33, status: 3, mainText: '次回更新' },
          { id: 32, status: 2, mainText: '第3話' },
          { id: 31, mainText: '第2話', subText: '副題' },
        ],
      },
    }),
  });
  const info = await runtime.invoke('comic.loadInfo', ['5']);
  assert.deepEqual(info.chapters, [
    { id: '31', title: '第2話 副題' },
    { id: '32', title: '[App] 第3話', externalUrl: 'https://www.ganganonline.com/title/5' },
  ]);
  assert.deepEqual((await runtime.invoke('comic.loadPages', ['5', '31'])).map((page) => page.url), [
    'https://www.ganganonline.com/secure/p1.webp?hash=a',
  ]);
  await assert.rejects(runtime.invoke('comic.loadPages', ['5', '32']), /公开期/);
});

// ─────────────── The Duck ───────────────

const duckItem = (id, rating) =>
  '<a href="/' + id + '/"> <img src="/media/' + id + '.jpg" width="80px"/> </a><div><a class="size24 yanone blue" href="/' + id + '/">' +
  id + ' &amp; co</a> by <a class="blue size18" href="/user/bob/">bob</a><span class="size10 bold darkgray">' + rating +
  '</span><p class="comicdescparagraphs">One<br/>Two</p></div>';

test('The Duck：只请求和列出全年龄、青少年分级', async () => {
  const { runtime, seen } = setup('theduck', {
    '/search/': html(duckItem('Cat', 'Teen, 73 pages') + duckItem('Dark', 'Mature, 9 pages') + duckItem('Gore', 'Adult, 2 pages')),
  });
  const page = await runtime.invoke('search.load', ['cat', [], 1]);
  assert.deepEqual(seen[0].searchParams.getAll('rating'), ['E', 'T']);
  assert.deepEqual(page, {
    comics: [{
      id: 'Cat', title: 'Cat & co', subtitle: 'bob', cover: 'https://www.theduckwebcomics.com/media/Cat.jpg',
      description: 'Teen, 73 pages · One Two',
    }],
    maxPage: 1,
  });
});

test('The Duck：每 20 页一话，更新后旧分组不变，翻到那页才取图', async () => {
  let count = 43;
  const { runtime, seen } = setup('theduck', {
    '/My_Comic/$': () => {
      let options = '';
      for (let i = count; i >= 1; i--) options += '<option value="' + (100 + i) + '"> - Page ' + i + '</option>';
      return html(
        '<meta property="og:title" content="My Comic on The Duck : Page 43"/><meta property="og:image" content="/media/c.jpg"/>' +
          '<select id="page_dropdown" onchange="x">' + options + '</select><p class="info"><a href="/user/bob/">bob</a>',
      );
    },
    '/My_Comic/122/': html('<img class="page-image" src="/media/p22.jpg" />'),
    '/My_Comic/123/': html('<object></object>'),
  });
  const info = await runtime.invoke('comic.loadInfo', ['My_Comic']);
  assert.equal(info.title, 'My Comic');
  assert.deepEqual(info.authors, ['bob']);
  assert.deepEqual(info.chapters.map((item) => [item.id, item.title, item.pageCount]), [
    ['101', 'Pages 1–20 · Page 1', 20],
    ['121', 'Pages 21–40 · Page 21', 20],
    ['141', 'Pages 41–43 · Page 41', 3],
  ]);
  count = 45;
  const updated = await runtime.invoke('comic.loadInfo', ['My_Comic']);
  assert.deepEqual(updated.chapters.map((item) => item.id), ['101', '121', '141']);

  const before = seen.length;
  const pages = await runtime.invoke('comic.loadPages', ['My_Comic', '121']);
  assert.equal(pages.length, 20);
  assert.equal(seen.length, before, '目录刚取过，不用再请求');
  assert.equal(
    (await runtime.invoke('comic.resolvePage', ['My_Comic', '121', pages[1]])).url,
    'https://www.theduckwebcomics.com/media/p22.jpg',
  );
  await assert.rejects(runtime.invoke('comic.resolvePage', ['My_Comic', '121', pages[2]]), /没有图片/);
  await assert.rejects(runtime.invoke('comic.loadPages', ['My_Comic', '999']), /不在目录/);
});
