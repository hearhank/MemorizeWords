// 按考纲级别把内置词典切成分级词库：初中 / 高中 / 四级 / 六级 / 常用短语。
// 词库只保存拼写引用，释义、音标、词性一律来自系统词典。
// 每个级别单独成库；单级超过 1200 词才切分，切完每库 700–1200 词，
// 库内按词频升序（越靠前越常用），每单元约 100 词。
//
// 用法：node scripts/gen-libraries.mjs
// 产物：rawfile/library_NN.json、library_packs.json
// 旧的 library_NN.json 会被清除重写，避免与索引不一致。

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const DICT_FILE = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json');
const OUT_DIR = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile');

const WORDS_PER_UNIT = 100;
const TARGET_PACK_SIZE = 1000;
// 低于这个量级不再切分：宁可一个库小一点，也不要把同一级别拆碎
const SPLIT_ABOVE = 1200;

const LEVELS = [
  { key: 'zk', en: 'Junior High', zh: '初中' },
  { key: 'gk', en: 'Senior High', zh: '高中' },
  { key: 'cet4', en: 'CET-4', zh: '四级' },
  { key: 'cet6', en: 'CET-6', zh: '六级' },
  { key: 'phrase', en: 'Common phrases', zh: '常用短语' }
];

const PART_ZH = ['一', '二', '三', '四', '五', '六'];

function fail(message) {
  console.error('FAILED: ' + message);
  process.exit(1);
}

const dict = JSON.parse(fs.readFileSync(DICT_FILE, 'utf8'));
if (!Array.isArray(dict) || dict.length === 0) {
  fail('system dictionary is empty');
}
const unknown = dict.filter((entry) => !LEVELS.some((level) => level.key === entry.level));
if (unknown.length > 0) {
  fail(`${unknown.length} 条词条的 level 不在分级表里，第一条：${unknown[0].word} (${unknown[0].level})`);
}

function rank(entry) {
  if (entry.frq > 0) return entry.frq;
  if (entry.bnc > 0) return entry.bnc + 1000000;
  return Number.MAX_SAFE_INTEGER;
}

const index = [];
const written = [];
const seen = new Set();
let packNo = 0;

for (const level of LEVELS) {
  const words = dict.filter((entry) => entry.level === level.key)
    .sort((a, b) => rank(a) - rank(b) || (a.word.toLowerCase() < b.word.toLowerCase() ? -1 : 1))
    .map((entry) => entry.word);
  if (words.length === 0) {
    fail(`${level.key} 没有匹配到任何词条`);
  }
  const packCount = words.length > SPLIT_ABOVE
    ? Math.max(2, Math.round(words.length / TARGET_PACK_SIZE))
    : 1;
  const size = Math.ceil(words.length / packCount);
  for (let p = 0; p < packCount; p++) {
    const chunk = words.slice(p * size, (p + 1) * size);
    if (chunk.length === 0) {
      continue;
    }
    for (const word of chunk) {
      const key = word.toLowerCase();
      if (seen.has(key)) {
        fail(`word appears in two packs: ${word}`);
      }
      seen.add(key);
    }

    packNo += 1;
    const id = `level-${String(packNo).padStart(2, '0')}`;
    const nameEn = packCount > 1
      ? `Level ${packNo} · ${level.en} (${p + 1}/${packCount})`
      : `Level ${packNo} · ${level.en}`;
    const nameZh = packCount > 1
      ? `第 ${packNo} 级 · ${level.zh}（${PART_ZH[p]}）`
      : `第 ${packNo} 级 · ${level.zh}`;

    const unitCount = Math.max(1, Math.round(chunk.length / WORDS_PER_UNIT));
    const unitSize = Math.ceil(chunk.length / unitCount);
    const units = [];
    for (let i = 0; i < chunk.length; i += unitSize) {
      units.push({ title: `Unit ${units.length + 1}`, words: chunk.slice(i, i + unitSize) });
    }

    const fileName = `library_${String(packNo).padStart(2, '0')}.json`;
    const body = { id, nameEn, nameZh, units };
    fs.writeFileSync(path.join(OUT_DIR, fileName), JSON.stringify(body, null, 1) + '\n', 'utf8');
    written.push(fileName);

    index.push({ id, nameEn, nameZh, units: units.length, words: chunk.length });
    console.log(`${fileName}  ${nameZh}  ${chunk.length} 词  ${units.length} 单元  ` +
      `首词 ${chunk[0]}  末词 ${chunk[chunk.length - 1]}`);
  }
}

fs.writeFileSync(path.join(OUT_DIR, 'library_packs.json'),
  JSON.stringify({ packs: index }, null, 1) + '\n', 'utf8');

// 清掉不再使用的旧词库包，否则索引与实际文件对不上
const stale = fs.readdirSync(OUT_DIR)
  .filter((name) => /^library_\d+\.json$/.test(name) && !written.includes(name));
for (const name of stale) {
  fs.unlinkSync(path.join(OUT_DIR, name));
  console.log(`removed stale ${name}`);
}

const total = index.reduce((sum, item) => sum + item.words, 0);
console.log(`\n完成：${index.length} 个词库，合计 ${total} 词，覆盖系统词典 ${seen.size} / ${dict.length}`);
if (seen.size !== dict.length) {
  fail(`coverage ${seen.size} != ${dict.length}，有词条没落进任何词库`);
}
