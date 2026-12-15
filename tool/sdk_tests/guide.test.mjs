import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { createFakeHost, createRuntime } from './harness.mjs';

test('开发指南中的示例可探索、搜索和读取章节', async () => {
  const doc = readFileSync(new URL('../../docs/source-sdk.md', import.meta.url), 'utf8');
  const manifest = JSON.parse(doc.split('```json')[1].split('```')[0]);
  assert.equal(manifest.id, 'demo.books');
  const runtime = createRuntime(createFakeHost(() => assert.fail('示例不应联网')).bridge);
  runtime.loadSource(doc.split('```js\n')[1].split('```')[0]);
  const { comics } = await runtime.invoke('explore.0.load', [1]);
  const [book] = await runtime.invoke('search.load', ['旅行', [], 1]);
  assert.deepEqual(book, comics[0]);
  const { chapters } = await runtime.invoke('comic.loadInfo', [book.id]);
  const pages = await runtime.invoke('comic.loadPages', [book.id, chapters[0].id]);
  assert.equal(pages[0].index, 0);
  assert.equal(pages[0].url, 'https://example.org/page1.jpg');
});
