// 把 assets/sources/ 下的内置源打成可安装的 zip，并生成源仓库索引 dist/sources/index.json。
//
// 用法：node tool/pack_sources.mjs [源id ...]
// 不传参数时打包全部内置源。zip 用 store（不压缩）写入：源包只有两个小文本文件，
// 省掉第三方 zip 依赖更划算。
//
// 输出的目录结构：
//   dist/sources/<id>-<version>.zip
//   dist/sources/index.json     {"sources":[{id,name,version,url,sha256}]}

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const sourcesDir = path.join(root, 'assets', 'sources');
const outDir = path.join(root, 'dist', 'sources');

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

function dosTime(date) {
  const time = (date.getHours() << 11) | (date.getMinutes() << 5) | (date.getSeconds() >> 1);
  const day = ((date.getFullYear() - 1980) << 9) | ((date.getMonth() + 1) << 5) | date.getDate();
  return { time, day };
}

/// [stamp] 是包里各文件的最新修改时间。用文件时间而不是当前时间，同样的源每次打出同样的字节，sha256 也稳定。
function zip(entries, stamp) {
  const { time, day } = dosTime(stamp);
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

const wanted = process.argv.slice(2);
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
const index = [];

for (const id of ids) {
  const dir = path.join(sourcesDir, id);
  const manifestPath = path.join(dir, 'manifest.json');
  const scriptPath = path.join(dir, 'main.js');
  if (!fs.existsSync(manifestPath) || !fs.existsSync(scriptPath)) {
    console.error(`跳过 ${id}：缺少 manifest.json 或 main.js`);
    continue;
  }
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  const files = fs.readdirSync(dir).sort();
  const entries = files.map((name) => ({ name, data: fs.readFileSync(path.join(dir, name)) }));
  const stamp = files.reduce(
    (latest, name) => (fs.statSync(path.join(dir, name)).mtime > latest ? fs.statSync(path.join(dir, name)).mtime : latest),
    new Date(0),
  );
  const bytes = zip(entries, stamp);
  const file = `${id}-${manifest.version}.zip`;
  fs.writeFileSync(path.join(outDir, file), bytes);
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');
  index.push({ id: manifest.id ?? id, name: manifest.name ?? id, version: manifest.version, url: file, sha256 });
  console.log(`打包 ${id} ${manifest.version} → dist/sources/${file}（${bytes.length} 字节，sha256 ${sha256}）`);
}

fs.writeFileSync(path.join(outDir, 'index.json'), JSON.stringify({ sources: index }, null, 2) + '\n');
console.log(`写入 dist/sources/index.json（${index.length} 个源）`);
