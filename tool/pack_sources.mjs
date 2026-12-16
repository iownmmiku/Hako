// 把 assets/sources/ 下的内置源打成可安装的 zip，并生成源仓库索引。
//
// 用法：node tool/pack_sources.mjs [--out 目录] [--force] [源id ...]
// 不传源 id 时打包全部内置源，并删掉输出目录里已经不在索引中的旧 zip。
// zip 用 store（不压缩）写入：源包只有两个小文本文件，省掉第三方 zip 依赖更划算。
//
// 默认输出到 repo/，也就是应用里的官方源仓库（经 jsDelivr 读取 GitHub 上的这个目录）：
//   repo/<id>-<version>.zip
//   repo/index.json     {"name":"…","sources":[{id,name,version,url,sha256,…}]}
//
// 同样的源文件总是打出同样的字节（固定时间戳、统一 LF 换行），所以 sha256 稳定，
// 在哪台机器上打都一样。如果源的内容变了、版本号却没升，已经装了这个版本的用户收不到更新，
// 这时脚本会报错退出；确实要覆盖时加 --force。

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const sourcesDir = path.join(root, 'assets', 'sources');

const args = process.argv.slice(2);
let outDir = path.join(root, 'repo');
let force = false;
const wanted = [];
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--out') outDir = path.resolve(args[++i] ?? '');
  else if (args[i] === '--force') force = true;
  else wanted.push(args[i]);
}

// ─────────────── 最小 zip 写入（store） ───────────────

const crcTable = (() => {
  const table = new Int32Array(256);
  for (let i = 0; i < 256; i++) {
    let value = i;
    for (let bit = 0; bit < 8; bit++) value = value & 1 ? 0xedb88320 ^ (value >>> 1) : value >>> 1;
    table[i] = value;
  }
  return table;
})();

function crc32(bytes) {
  let crc = -1;
  for (const byte of bytes) crc = crcTable[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  return (crc ^ -1) >>> 0;
}

// 所有文件都记成 1980-01-01 00:00（DOS 时间的起点）。文件的修改时间随 checkout 变化，
// 用它的话换台机器打出来的 sha256 就不一样了。
const fixedTime = 0;
const fixedDay = (1 << 5) | 1;

function zip(entries) {
  const time = fixedTime;
  const day = fixedDay;
  const locals = [];
  const centrals = [];
  let offset = 0;

  for (const entry of entries) {
    const name = Buffer.from(entry.name, 'utf8');
    const data = Buffer.from(entry.data);
    const sum = crc32(data);

    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4);
    local.writeUInt16LE(0x0800, 6); // 文件名按 UTF-8
    local.writeUInt16LE(0, 8); // store
    local.writeUInt16LE(time, 10);
    local.writeUInt16LE(day, 12);
    local.writeUInt32LE(sum, 14);
    local.writeUInt32LE(data.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(name.length, 26);
    local.writeUInt16LE(0, 28);
    locals.push(local, name, data);

    const central = Buffer.alloc(46);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(20, 4);
    central.writeUInt16LE(20, 6);
    central.writeUInt16LE(0x0800, 8);
    central.writeUInt16LE(0, 10);
    central.writeUInt16LE(time, 12);
    central.writeUInt16LE(day, 14);
    central.writeUInt32LE(sum, 16);
    central.writeUInt32LE(data.length, 20);
    central.writeUInt32LE(data.length, 24);
    central.writeUInt16LE(name.length, 28);
    central.writeUInt16LE(0, 30);
    central.writeUInt16LE(0, 32);
    central.writeUInt16LE(0, 34);
    central.writeUInt16LE(0, 36);
    central.writeUInt32LE(0, 38);
    central.writeUInt32LE(offset, 42);
    centrals.push(central, name);

    offset += local.length + name.length + data.length;
  }

  const centralBuffer = Buffer.concat(centrals);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(0, 4);
  end.writeUInt16LE(0, 6);
  end.writeUInt16LE(entries.length, 8);
  end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(centralBuffer.length, 12);
  end.writeUInt32LE(offset, 16);
  end.writeUInt16LE(0, 20);
  return Buffer.concat([...locals, centralBuffer, end]);
}

// ─────────────── 打包 ───────────────

const textFile = /\.(js|json|md|txt)$/i;

/// 文本统一成 LF，Windows 上 checkout 成 CRLF 时打出来的包也一样。
function readEntry(dir, name) {
  const data = fs.readFileSync(path.join(dir, name));
  if (!textFile.test(name)) return { name, data };
  return { name, data: Buffer.from(data.toString('utf8').replace(/\r\n/g, '\n'), 'utf8') };
}

const ids = fs
  .readdirSync(sourcesDir)
  .filter((name) => fs.statSync(path.join(sourcesDir, name)).isDirectory())
  .filter((name) => wanted.length === 0 || wanted.includes(name))
  .sort();

if (ids.length === 0) {
  console.error('没有可打包的源：' + sourcesDir);
  process.exit(1);
}

fs.mkdirSync(outDir, { recursive: true });
const indexPath = path.join(outDir, 'index.json');
const relOut = path.relative(root, outDir).replaceAll('\\', '/') || '.';

// 只打部分源时，其余源沿用原来的索引条目。
const previous = new Map();
if (wanted.length > 0 && fs.existsSync(indexPath)) {
  for (const entry of JSON.parse(fs.readFileSync(indexPath, 'utf8')).sources ?? []) previous.set(entry.id, entry);
}

const stale = [];
for (const id of ids) {
  const dir = path.join(sourcesDir, id);
  const manifestPath = path.join(dir, 'manifest.json');
  const scriptPath = path.join(dir, 'main.js');
  if (!fs.existsSync(manifestPath) || !fs.existsSync(scriptPath)) {
    console.error(`跳过 ${id}：缺少 manifest.json 或 main.js`);
    continue;
  }
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  const entries = fs
    .readdirSync(dir)
    .filter((name) => fs.statSync(path.join(dir, name)).isFile())
    .sort()
    .map((name) => readEntry(dir, name));
  const bytes = zip(entries);
  const file = `${id}-${manifest.version}.zip`;
  const target = path.join(outDir, file);
  if (fs.existsSync(target) && !fs.readFileSync(target).equals(bytes) && !force) {
    stale.push(`${id} ${manifest.version}`);
    continue;
  }
  fs.writeFileSync(target, bytes);
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');
  const entry = { id: manifest.id ?? id, name: manifest.name ?? id, version: manifest.version, url: file, sha256 };
  for (const key of ['description', 'author', 'lang', 'minAppVersion']) {
    if (typeof manifest[key] === 'string' && manifest[key]) entry[key] = manifest[key];
  }
  if (manifest.nsfw === true) entry.nsfw = true;
  previous.set(entry.id, entry);
  console.log(`打包 ${id} ${manifest.version} → ${relOut}/${file}（${bytes.length} 字节，sha256 ${sha256}）`);
}

if (stale.length > 0) {
  console.error(`这些源的内容变了，但版本号没升，已装这个版本的用户收不到更新：${stale.join('、')}`);
  console.error('请先在 manifest.json 里升版本号；确实要覆盖同版本的包时加 --force。');
  process.exit(1);
}

const index = [...previous.values()].sort((a, b) => a.id.localeCompare(b.id));
fs.writeFileSync(indexPath, JSON.stringify({ name: '次元匣官方源', sources: index }, null, 2) + '\n');
console.log(`写入 ${relOut}/index.json（${index.length} 个源）`);

// 打全部源时，清掉索引里已经没有的旧版本 zip。
if (wanted.length === 0) {
  const keep = new Set(index.map((entry) => entry.url));
  for (const name of fs.readdirSync(outDir)) {
    if (name.endsWith('.zip') && !keep.has(name)) {
      fs.rmSync(path.join(outDir, name));
      console.log(`删除旧包 ${relOut}/${name}`);
    }
  }
}
