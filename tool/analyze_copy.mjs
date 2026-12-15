// 用法：node tool/analyze_copy.mjs [--dry-run]
// 分析服务在中文路径下会崩溃。只为分析创建临时副本，测试仍在原项目运行。
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const projectDir = path.resolve(import.meta.dirname, '..');
const nonAscii = /[^\x00-\x7f]/;
const packageConfig = '.dart_tool/package_config.json';
const inputs = [
  'lib', 'test', 'pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml',
  packageConfig, '.dart_tool/package_graph.json',
];

function warnIfStale() {
  const mtime = (file) => fs.statSync(path.join(projectDir, file)).mtimeMs;
  const configTime = mtime(packageConfig);
  if (configTime < mtime('pubspec.yaml') || configTime < mtime('pubspec.lock')) {
    console.warn('依赖可能已变化，请先开启开发者模式后运行 flutter pub get。');
  }
}

// 按缩进取出指定键的子块，去掉公共缩进，避免读到 dependencies 下的 flutter。
function childBlock(lines, key) {
  const index = lines.indexOf(key + ':');
  if (index === -1) return [];
  const block = [];
  for (const line of lines.slice(index + 1)) {
    if (!line.startsWith(' ')) break;
    block.push(line);
  }
  const indent = block[0]?.search(/\S/);
  return block.map((line) => line.slice(indent));
}

function assetDirectories() {
  const lines = fs.readFileSync(path.join(projectDir, 'pubspec.yaml'), 'utf8')
    .split(/\r?\n/)
    .map((line) => line.replace(/\s+#.*$/, '').trimEnd())
    .filter((line) => line && !line.startsWith('#'));
  const dirs = [];
  for (const line of childBlock(childBlock(lines, 'flutter'), 'assets')) {
    // 只为以斜杠结尾的目录声明建空目录，不复制资源内容。
    const match = /^-\s+(?:path:\s+)?(['"]?)(.+\/)\1$/.exec(line);
    if (!match) continue;
    const dir = match[2];
    if (path.parse(dir).root || dir.split(/[\\/]/).includes('..')) {
      throw new Error('资源目录必须在项目内：' + dir);
    }
    dirs.push(dir);
  }
  return dirs;
}

function analyze(cwd) {
  // Windows 的 flutter 是批处理文件，由 cmd 通过 PATH 调用。
  const result = spawnSync(process.env.ComSpec ?? 'cmd.exe',
    ['/d', '/c', 'flutter', '--no-version-check', 'analyze', '--no-pub'],
    { cwd, stdio: 'inherit' });
  if (result.error) throw result.error;
  return result.status ?? 1;
}

function main() {
  warnIfStale();
  const dryRun = process.argv.includes('--dry-run');
  if (!nonAscii.test(projectDir)) {
    if (!dryRun) return analyze(projectDir);
    console.log('原地分析，无需复制：' + projectDir);
    return 0;
  }

  const prefix = path.join(os.tmpdir(), 'hako-analyze-');
  if (nonAscii.test(prefix)) throw new Error('TEMP 路径含有非 ASCII 字符：' + os.tmpdir());
  const dirs = assetDirectories();
  if (dryRun) {
    console.log('临时目录：' + prefix + 'XXXXXX');
    for (const file of inputs) console.log('复制  ' + file);
    for (const dir of dirs) console.log('建空目录  ' + dir);
    return 0;
  }

  const tempDir = fs.mkdtempSync(prefix);
  try {
    for (const file of inputs) {
      fs.cpSync(path.join(projectDir, file), path.join(tempDir, file), { recursive: true });
    }
    for (const dir of dirs) fs.mkdirSync(path.join(tempDir, dir), { recursive: true });
    return analyze(tempDir);
  } finally {
    // Windows 上文件句柄可能稍后才释放。重试后仍失败时报告路径，保留分析的退出码。
    try {
      fs.rmSync(tempDir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
    } catch (error) {
      console.error('无法删除分析副本 ' + tempDir, error.message);
    }
  }
}

process.exitCode = main();
