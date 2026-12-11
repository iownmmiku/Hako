// sqlite3 包的构建钩子在构建时会从 GitHub 下载预编译的 SQLite 库，而钩子自己不带超时：
// 直连 GitHub 一旦挂住，整个构建就会无限期停在那里。这里先用带超时和重试的 curl 把文件
// 下好，核对包里写死的 sha256 后放进钩子的缓存目录，钩子命中缓存后就不再联网。
//
// 用法：node tool/fetch_sqlite_prebuilt.mjs     （已缓存且哈希一致时什么也不下载）

import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const projectDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const cacheRoot = path.join(projectDir, '.dart_tool', 'hooks_runner', 'shared', 'sqlite3', 'build');
const downloadUrl = 'https://github.com/simolus3/sqlite3.dart/releases/download';
const attempts = 6;

// 发布包里的文件名 → 钩子缓存里使用的文件名。
// Android 三个 ABI 对应 split-per-abi 的三个 APK，Windows x64 是本机跑 flutter test 用的。
const targets = [
  ['libsqlite3.arm.android.so', 'libsqlite3.so'],
  ['libsqlite3.arm64.android.so', 'libsqlite3.so'],
  ['libsqlite3.x64.android.so', 'libsqlite3.so'],
  ['sqlite3.x64.windows.dll', 'sqlite3.dll'],
];

function sha256(file) {
  return createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

/** 从 pubspec.lock 里读出 sqlite3 的版本。 */
function lockedVersion() {
  const lock = fs
    .readFileSync(path.join(projectDir, 'pubspec.lock'), 'utf8')
    .replaceAll('\r\n', '\n');
  const match = /\n  sqlite3:\n(?:.*\n)*?    version: "([^"]+)"/.exec(lock);
  if (!match) throw new Error('pubspec.lock 里没有 sqlite3，先运行 flutter pub get');
  return match[1];
}

/** 在 pub 缓存里找到 sqlite3 的包目录（镜像的主机名不固定，所以按目录名找）。 */
function findPackageDir(version) {
  const pubCache = process.env.PUB_CACHE ?? path.join(process.env.LOCALAPPDATA, 'Pub', 'Cache');
  const hosted = path.join(pubCache, 'hosted');
  for (const host of fs.readdirSync(hosted)) {
    const dir = path.join(hosted, host, `sqlite3-${version}`);
    if (fs.existsSync(path.join(dir, 'lib', 'src', 'hook', 'asset_hashes.dart'))) return dir;
  }
  throw new Error(`在 ${hosted} 下找不到 sqlite3-${version}`);
}

/** 读出发布标签，以及“发布文件名 → sha256”的对照表。 */
function readHashes(packageDir) {
  const source = fs.readFileSync(path.join(packageDir, 'lib', 'src', 'hook', 'asset_hashes.dart'), 'utf8');
  const tag = /const String\? releaseTag = '([^']+)'/.exec(source)?.[1];
  if (!tag) throw new Error('asset_hashes.dart 里没有 releaseTag');
  const hashes = new Map();
  for (const [, name, hash] of source.matchAll(/^\s*'([^']+)':\s*'([0-9a-f]{64})'/gm)) {
    hashes.set(name, hash);
  }
  return { tag, hashes };
}

function main() {
  const { tag, hashes } = readHashes(findPackageDir(lockedVersion()));
  const failed = [];

  for (const [name, cachedName] of targets) {
    const hash = hashes.get(name);
    if (!hash) {
      throw new Error(`这个版本的 sqlite3 没有叫 ${name} 的文件，需要更新上面的 targets 表`);
    }
    const file = path.join(cacheRoot, `download-${hash.slice(0, 8)}`, cachedName);
    if (fs.existsSync(file) && sha256(file) === hash) {
      console.log(`已缓存  ${name}`);
      continue;
    }

    const url = `${downloadUrl}/${tag}/${name}`;
    let ok = false;
    for (let attempt = 1; attempt <= attempts && !ok; attempt++) {
      const started = Date.now();
      fs.mkdirSync(path.dirname(file), { recursive: true });
      const partial = `${file}.download`;
      fs.rmSync(partial, { force: true });
      // curl 会遵循 HTTPS_PROXY 环境变量，开着代理时自然走代理。
      const curl = spawnSync(
        'curl',
        ['-sSL', '--connect-timeout', '20', '--max-time', '150', '-o', partial, url],
        { stdio: ['ignore', 'ignore', 'pipe'], encoding: 'utf8' },
      );
      const seconds = ((Date.now() - started) / 1000).toFixed(1);
      if (fs.existsSync(partial) && sha256(partial) === hash) {
        fs.renameSync(partial, file);
        console.log(`已下载  ${name}  第 ${attempt} 次成功，${seconds}s`);
        ok = true;
      } else {
        fs.rmSync(partial, { force: true });
        console.log(`重试中  ${name}  第 ${attempt}/${attempts} 次失败（${seconds}s）：${curl.stderr.trim().split('\n').pop() ?? '无输出'}`);
      }
    }
    if (!ok) failed.push(name);
  }

  if (failed.length > 0) {
    console.error(`\n没能下载：${failed.join('、')}`);
    console.error('构建钩子会自己再试一次；它同样遵循 HTTPS_PROXY，开着代理时可以直接重新构建。');
    process.exitCode = 1;
  }
}

main();
