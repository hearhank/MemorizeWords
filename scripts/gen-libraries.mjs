// 按考纲分级把内置词典切成两个分级词库：初中（tag 含 zk）与高中（tag 只含 gk）。
// 词库只保存拼写引用，释义、音标、词性一律来自系统词典。
// 库内按词频升序排列（越靠前越常用），每单元约 100 词。
//
// 用法：node scripts/gen-libraries.mjs
// 产物：rawfile/library_01.json、library_02.json、library_packs.json
// 旧的多余 library_0N.json 会被删除，避免与索引不一致。

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const DICT_FILE = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json');
const OUT_DIR = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile');

const WORDS_PER_UNIT = 100;

const PACKS = [
  { id: 'level-01', names: ['Level 1 · Junior High', '第 1 级 · 初中'], match: (tags) => tags.includes('zk') },
  { id: 'level-02', names: ['Level 2 · Senior High', '第 2 级 · 高中'], match: (tags) => tags.includes('gk') && !tags.includes('zk') }
];

function fail(message) {
  console.error('FAILED: ' + message);
  process.exit(1);
}

const dict = JSON.parse(fs.readFileSync(DICT_FILE, 'utf8'));
if (!Array.isArray(dict) || dict.length === 0) {
  fail('system dictionary is empty');
}

const tagged = dict.filter((entry) => Array.isArray(entry.tags));
if (tagged.length !== dict.length) {
  fail(`BOM: ${dict.length - tagged.length} 条词条没有 tags，词典不是本脚本生成的`);
}

function rank(entry) {
  if (entry.frq > 0) return entry.frq;
  if (entry.bnc > 0) return entry.bnc + 1000000;
  return Number.MAX_SAFE_INTEGER;
}

const index = [];
const written = [];
const seen = new Set();

PACKS.forEach((pack, packIndex) => {
  const words = tagged.filter((entry) => pack.match(entry.tags))
    .sort((a, b) => rank(a) - rank(b) || (a.word.toLowerCase() < b.word.toLowerCase() ? -1 : 1))
    .map((entry) => entry.word);
  if (words.length === 0) {
    fail(`${pack.id} 没有匹配到任何词条`);
  }
  for (const word of words) {
    const key = word.toLowerCase();
    if (seen.has(key)) fail(`word appears in two packs: ${word}`);
    seen.add(key);
  }

  const unitCount = Math.max(1, Math.round(words.length / WORDS_PER_UNIT));
  const size = Math.ceil(words.length / unitCount);
  const units = [];
  for (let i = 0; i < words.length; i += size) {
    units.push({ title: `Unit ${units.length + 1}`, words: words.slice(i, i + size) });
  }

  const fileName = `library_${String(packIndex + 1).padStart(2, '0')}.json`;
  const body = { id: pack.id, nameEn: pack.names[0], nameZh: pack.names[1], units };
  fs.writeFileSync(path.join(OUT_DIR, fileName), JSON.stringify(body, null, 1) + '\n', 'utf8');
  written.push(fileName);

  index.push({
    id: pack.id,
    nameEn: pack.names[0],
    nameZh: pack.names[1],
    units: units.length,
    words: words.length
  });
  console.log(`${fileName}  ${pack.names[1]}  ${words.length} 词  ${units.length} 单元  ` +
    `首词 ${words[0]}  末词 ${words[words.length - 1]}`);
});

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
