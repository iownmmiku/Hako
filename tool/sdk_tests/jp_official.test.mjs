// Sunday Webry、Comic Days、くらげバンチ 三个日文官方源的测试。
// 三个站共用 gigaviewer 的页面结构，样本按 2026-12 的真实响应裁剪。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

const fixture = (id, name) => fs.readFileSync(new URL('./fixtures/' + id + '/' + name, import.meta.url), 'utf8');
const html = (body, status = 200) => ({ status, headers: { 'content-type': 'text/html; charset=utf-8' }, body });
const xml = (body, status = 200) => ({ status, headers: { 'content-type': 'application/atom+xml; charset=utf-8' }, body });

/** 加载内置源 [id]。[routes] 的键是匹配「域名 + 路径 + 查询」的正则。 */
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

for (const id of ['sundaywebry', 'comicdays', 'kuragebunch']) {
  test(id + '：空关键词不发请求，清单和脚本对得上', async () => {
    const { runtime, seen } = setup(id);
    assert.ok(runtime.describe().explore.length >= 1);
    const page = await runtime.invoke('search.load', ['  ', [], 1]);
    assert.deepEqual(page.comics, []);
    assert.equal(seen.length, 0);
    const manifest = JSON.parse(fs.readFileSync(new URL('../../assets/sources/' + id + '/manifest.json', import.meta.url), 'utf8'));
    assert.equal(manifest.id, id);
    assert.equal(manifest.nsfw, false);
    assert.equal(manifest.lang, 'ja');
  });
}

// ─────────────── Sunday Webry ───────────────

const suSeries = { 'sunday-webry\\.com/series$': html(fixture('sundaywebry', 'series.html')) };
const suEpisode = 'sunday-webry\\.com/episode/3269754496660551554$';

test('Sunday Webry：连载一览解析卡片，翻页取本地列表', async () => {
  const { runtime } = setup('sundaywebry', suSeries);
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, 'episode/12207421984539609620');
  assert.equal(page.comics[0].title, 'あまねくゼロン');
  assert.equal(page.comics[0].subtitle, '山下葉久/藤木俊');
  assert.equal(page.comics[0].description, 'ゼロンが導く未来とは？');
  assert.match(page.comics[0].cover, /^https:\/\/cdn-scissors\.gigaviewer\.com\//);
  assert.equal(page.maxPage, 1);

  const beyond = await runtime.invoke('explore.0.load', [2]);
  assert.deepEqual(beyond.comics, []);
});

test('Sunday Webry：搜索是在连载一览上本地过滤（书名、作者、简介）', async () => {
  const { runtime } = setup('sundaywebry', suSeries);
  const byTitle = await runtime.invoke('search.load', ['あまねく', [], 1]);
  assert.deepEqual(byTitle.comics.map((comic) => comic.title), ['あまねくゼロン']);
  const byAuthor = await runtime.invoke('search.load', ['波切', [], 1]);
  assert.deepEqual(byAuthor.comics.map((comic) => comic.title), ['レッドブルー']);
  const byDesc = await runtime.invoke('search.load', ['MMA', [], 1]);
  assert.deepEqual(byDesc.comics.map((comic) => comic.title), ['レッドブルー']);
  const none = await runtime.invoke('search.load', ['存在しない作品', [], 1]);
  assert.deepEqual(none.comics, []);
});

test('Sunday Webry：详情读 episode-json 的系列信息，目录取 Atom feed 并翻成正序', async () => {
  const { runtime, seen } = setup('sundaywebry', {
    [suEpisode]: html(fixture('sundaywebry', 'episode.html')),
    'sunday-webry\\.com/atom/series/3269754496660548419$': xml(fixture('sundaywebry', 'feed.xml')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['episode/3269754496660551554']);
  assert.equal(details.title, 'レッドブルー');
  assert.equal(details.cover, 'https://cdn-scissors.gigaviewer.com/image/scale/39a9f9aa/enlarge=0;height=484');
  assert.match(details.description, /^日陰者の道を歩んできた主人公・青葉/);
  assert.deepEqual(details.chapters.map((chapter) => chapter.title), [
    '第1話 譲れないもの',
    '第2話 大嫌い同盟',
    '第217話 レッドサイド⑦',
  ]);
  assert.equal(details.chapters[0].id, '3269754496660551554');
  assert.equal(details.chapters[0].publishedAt, '2022-01-11T15:00:00Z');
  assert.equal(details.chapters[0].externalUrl, 'https://www.sunday-webry.com/episode/3269754496660551554');
  assert.ok(details.chapters.every((chapter) => chapter.externalUrl.startsWith('https://www.sunday-webry.com/episode/')));
  assert.equal(seen[1].host, 'www.sunday-webry.com');
});

test('Sunday Webry：页面里没有 episode-json 时报错', async () => {
  const missing = setup('sundaywebry', { [suEpisode]: html('<html>服务器维护中</html>') });
  await assert.rejects(missing.runtime.invoke('comic.loadInfo', ['episode/3269754496660551554']), /找不到这部作品/);
});

for (const id of ['sundaywebry', 'comicdays', 'kuragebunch']) {
  test(id + '：不在应用里取图，loadPages 直接报错，不发请求', async () => {
    const { runtime, seen } = setup(id);
    await assert.rejects(runtime.invoke('comic.loadPages', ['episode/1', '1']), /请到官网看/);
    assert.equal(seen.length, 0);
  });
}

// ─────────────── Comic Days ───────────────

test('Comic Days：首页卡片解析，重复条目去重', async () => {
  const { runtime } = setup('comicdays', { '^comic-days\\.com/$': html(fixture('comicdays', 'home.html')) });
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.deepEqual(page.comics.map((comic) => comic.id), [
    'series/12207421984513874141/first_episode',
    'episode/10834108156633416277',
    'episode/12207421984611478932',
  ]);
  assert.equal(page.comics[0].title, 'パスワードー風浜電子探偵団事件ノートー');
  assert.equal(page.comics[0].cover, 'https://cdn-img.comic-days.com/public/banner/12207421984660661789');
  assert.equal(page.maxPage, 1);

  const beyond = await runtime.invoke('explore.0.load', [2]);
  assert.deepEqual(beyond.comics, []);
});

test('Comic Days：搜索解析服务端结果，id 存 /episode/{id}', async () => {
  const { runtime, seen } = setup('comicdays', {
    '^comic-days\\.com/search\\?q=': html(fixture('comicdays', 'search.html')),
  });
  const page = await runtime.invoke('search.load', ['パスワード', [], 1]);
  assert.equal(seen[0].searchParams.get('q'), 'パスワード');
  assert.deepEqual(page.comics.map((comic) => comic.id), [
    'episode/12207421984611478932',
    'episode/12207421984530000001',
  ]);
  assert.deepEqual(page.comics.map((comic) => comic.title), ['パスワードー風浜電子探偵団事件ノートー', '雨夜の月']);
  assert.equal(page.maxPage, 1);
});

test('Comic Days：详情从系列页或话页都能读，目录翻成正序', async () => {
  const routes = {
    'comic-days\\.com/(episode/12207421984611478932|series/12207421984513874141/first_episode)$': html(
      fixture('comicdays', 'episode.html'),
    ),
    'comic-days\\.com/atom/series/12207421984513874141$': xml(fixture('comicdays', 'feed.xml')),
  };
  const { runtime } = setup('comicdays', routes);
  for (const id of ['episode/12207421984611478932', 'series/12207421984513874141/first_episode']) {
    const details = await runtime.invoke('comic.loadInfo', [id]);
    assert.equal(details.title, 'パスワードー風浜電子探偵団事件ノートー');
    assert.deepEqual(details.chapters.map((chapter) => chapter.title), ['第一話 一ダースのシュークリーム', '第二話 急がばまわれ']);
    assert.equal(details.chapters[0].id, '12207421984611478932');
    assert.equal(details.chapters[0].externalUrl, 'https://comic-days.com/episode/12207421984611478932');
    assert.match(details.description, /^マコト、みずき/);
  }
});

// ─────────────── くらげバンチ ───────────────

const kbSeries = { 'kuragebunch\\.com/series/kuragebunch$': html(fixture('kuragebunch', 'series.html')) };

test('くらげバンチ：连载一览解析卡片，翻页取本地列表', async () => {
  const { runtime } = setup('kuragebunch', kbSeries);
  const page = await runtime.invoke('explore.0.load', [1]);
  assert.equal(page.comics.length, 2);
  assert.equal(page.comics[0].id, 'episode/12207421984530389204');
  assert.equal(page.comics[0].title, '龍ノ国幻想');
  assert.equal(page.comics[0].subtitle, '三川みり/霜月かいり');
  assert.equal(page.comics[0].description, '運命に抗う、男女逆転宮廷ファンタジー！');
  assert.equal(page.comics[0].cover, 'https://cdn-scissors.gigaviewer.com/image/scale/f925');
  assert.equal(page.comics[1].title, '黒雪姫と七人の怪物');
});

test('くらげバンチ：搜索走服务端结果页', async () => {
  const { runtime, seen } = setup('kuragebunch', {
    'kuragebunch\\.com/search\\?q=': html(fixture('kuragebunch', 'search.html')),
  });
  const page = await runtime.invoke('search.load', ['龍ノ国', [], 1]);
  assert.equal(seen[0].searchParams.get('q'), '龍ノ国');
  assert.equal(page.comics.length, 1);
  assert.equal(page.comics[0].id, 'episode/12207421984530389204');
  assert.equal(page.comics[0].title, '龍ノ国幻想');
  assert.equal(page.comics[0].cover, 'https://cdn-img.kuragebunch.com/public/series-thumbnail/12207421984530388417-8e54963899362d75e2be05be5cc3b92c');
});

test('くらげバンチ：详情读系列信息和目录，每话带官网链接', async () => {
  const { runtime } = setup('kuragebunch', {
    'kuragebunch\\.com/episode/12207421984530389204$': html(fixture('kuragebunch', 'episode.html')),
    'kuragebunch\\.com/atom/series/12207421984530388417$': xml(fixture('kuragebunch', 'feed.xml')),
  });
  const details = await runtime.invoke('comic.loadInfo', ['episode/12207421984530389204']);
  assert.equal(details.title, '龍ノ国幻想');
  assert.deepEqual(details.chapters.map((chapter) => chapter.title), [
    '第1話 物語のはじまり',
    '第2話 宮廷の闇',
    '第3話 竜の声',
  ]);
  assert.equal(details.chapters[0].id, '12207421984530389204');
  assert.match(details.description, /^龍の眠りを守る地で/);

  assert.deepEqual(details.chapters.map((chapter) => chapter.externalUrl.replace(/\d+$/, '')), [
    'https://kuragebunch.com/episode/',
    'https://kuragebunch.com/episode/',
    'https://kuragebunch.com/episode/',
  ]);
  assert.equal(details.chapters[0].externalUrl, 'https://kuragebunch.com/episode/12207421984530389204');
});
