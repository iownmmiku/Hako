// 官方源仓库 repo/ 必须和 assets/sources/ 一致：改了源却忘了重新打包（或忘了升版本号）时这里会失败。
// 运行：node --test tool/sdk_tests

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const repoDir = path.join(root, 'repo');
const script = path.join(root, 'tool', 'pack_sources.mjs');

function pack(outDir, ...args) {
  return execFileSync(process.execPath, [script, '--out', outDir, ...args], { encoding: 'utf8', stdio: 'pipe' });
}

test('repo/ 和重新打包的结果逐字节相同', () => {
  const out = fs.mkdtempSync(path.join(os.tmpdir(), 'hako-repo-'));
  try {
    pack(out);
    const expected = fs.readdirSync(out).sort();
    assert.deepEqual(
      fs.readdirSync(repoDir).sort(),
      expected,
      'repo/ 里的文件和打包结果不一致，运行 node tool/pack_sources.mjs 后提交',
    );
    for (const name of expected) {
      assert.ok(
        fs.readFileSync(path.join(repoDir, name)).equals(fs.readFileSync(path.join(out, name))),
        `repo/${name} 已过期，运行 node tool/pack_sources.mjs 后提交`,
      );
    }
  } finally {
    fs.rmSync(out, { recursive: true, force: true });
  }
});

test('索引列出全部内置源，带上清单里的说明和 NSFW 标记', () => {
  const index = JSON.parse(fs.readFileSync(path.join(repoDir, 'index.json'), 'utf8'));
  const ids = fs
    .readdirSync(path.join(root, 'assets', 'sources'))
    .filter((name) => fs.existsSync(path.join(root, 'assets', 'sources', name, 'manifest.json')))
    .sort();
  assert.deepEqual(index.sources.map((entry) => entry.id), ids);
  for (const entry of index.sources) {
    const manifest = JSON.parse(fs.readFileSync(path.join(root, 'assets', 'sources', entry.id, 'manifest.json'), 'utf8'));
    assert.equal(entry.version, manifest.version);
    assert.equal(entry.url, `${entry.id}-${manifest.version}.zip`);
    assert.match(entry.sha256, /^[0-9a-f]{64}$/);
    assert.equal(entry.nsfw === true, manifest.nsfw === true);
  }
});

test('源的内容变了但版本号没升时拒绝打包，加 --force 才覆盖', () => {
  const out = fs.mkdtempSync(path.join(os.tmpdir(), 'hako-repo-'));
  try {
    pack(out);
    const index = JSON.parse(fs.readFileSync(path.join(out, 'index.json'), 'utf8'));
    const { id, url } = index.sources[0];
    fs.appendFileSync(path.join(out, url), 'x');
    assert.throws(() => pack(out, id), (error) => error.status === 1 && /版本号没升/.test(error.stderr));
    pack(out, '--force', id);
    assert.ok(fs.readFileSync(path.join(out, url)).equals(fs.readFileSync(path.join(repoDir, url))));
  } finally {
    fs.rmSync(out, { recursive: true, force: true });
  }
});
