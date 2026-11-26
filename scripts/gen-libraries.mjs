// 把系统词库切成 10 个分级词库：PEP 5667 条按课本顺序，其余 ECDICT 补充词按字母序接在后面。
// 应用同时面向成人与儿童学习者，所以此处有意不做敏感词过滤，全量入库。
// 用法：node scripts/gen-libraries.mjs
// 产物：Words/src/main/resources/rawfile/library_01.json … library_10.json + library_packs.json

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const PEP_FILE = path.join(root, 'dictionary_cleanup', 'pep_dictionary.candidate.json');
const FULL_FILE = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json');
const OUT_DIR = path.join(root, 'Words', 'src', 'main', 'resources', 'rawfile');

const WORDS_PER_UNIT = 100;
const UNITS_PER_PACK = 10;
const WORDS_PER_PACK = WORDS_PER_UNIT * UNITS_PER_PACK;

const PACK_NAMES = [
  ['Level 1 · Basics', '第 1 级 · 入门'],
  ['Level 2 · Everyday', '第 2 级 · 日常'],
  ['Level 3 · Building', '第 3 级 · 进阶'],
  ['Level 4 · Wider', '第 4 级 · 拓展'],
  ['Level 5 · Deeper', '第 5 级 · 深入'],
  ['Level 6 · Advanced', '第 6 级 · 高阶'],
  ['Extra 1', '扩展 1'],
  ['Extra 2', '扩展 2'],
  ['Extra 3', '扩展 3'],
  ['Extra 4', '扩展 4']
];

function fail(message) {
  console.error('FAILED: ' + message);
  process.exit(1);
}

function key(word) {
  return word.trim().toLowerCase();
}

const pep = JSON.parse(fs.readFileSync(PEP_FILE, 'utf8'));
const full = JSON.parse(fs.readFileSync(FULL_FILE, 'utf8'));

if (!Array.isArray(pep) || !Array.isArray(full)) {
  fail('input json is not an array');
}

const pepWords = pep.map((item) => item.word).filter((word) => typeof word === 'string' && word.length > 0);
const fullWords = full.map((item) => item.word).filter((word) => typeof word === 'string' && word.length > 0);

const pepSeen = new Set();
for (const word of pepWords) {
  const id = key(word);
  if (pepSeen.has(id)) {
    fail('duplicate spelling inside PEP order: ' + word);
  }
  pepSeen.add(id);
}

const fullSeen = new Set();
for (const word of fullWords) {
  const id = key(word);
  if (fullSeen.has(id)) {
    fail('duplicate spelling inside system dictionary: ' + word);
  }
  fullSeen.add(id);
}

for (const id of pepSeen) {
  if (!fullSeen.has(id)) {
    fail('PEP word missing from system dictionary: ' + id);
  }
}

const extras = fullWords.filter((word) => !pepSeen.has(key(word)));

console.log(`PEP ${pepWords.length} 条，系统词库 ${fullWords.length} 条，ECDICT 补充 ${extras.length} 条`);

const pepPacks = Math.floor(pepWords.length / WORDS_PER_PACK);
const tailPep = pepWords.slice(pepPacks * WORDS_PER_PACK);
const tailExtra = extras.slice(0, WORDS_PER_PACK - tailPep.length);
const restExtra = extras.slice(WORDS_PER_PACK - tailPep.length);

console.log(`PEP 占满 ${pepPacks} 个库，第 ${pepPacks + 1} 库 = PEP 尾 ${tailPep.length} + 补充 ${tailExtra.length}`);
console.log(`补充词剩余 ${restExtra.length} 条`);

const packWords = [];
for (let i = 0; i < pepPacks; i++) {
  packWords.push(pepWords.slice(i * WORDS_PER_PACK, (i + 1) * WORDS_PER_PACK));
}
packWords.push(tailPep.concat(tailExtra));

if (restExtra.length % WORDS_PER_PACK !== 0) {
  fail(`remaining ${restExtra.length} words is not a multiple of ${WORDS_PER_PACK}`);
}
for (let i = 0; i < restExtra.length; i += WORDS_PER_PACK) {
  packWords.push(restExtra.slice(i, i + WORDS_PER_PACK));
}

if (packWords.length !== PACK_NAMES.length) {
  fail(`pack count ${packWords.length} != ${PACK_NAMES.length}`);
}

function unitTitleFor(packIndex, slice) {
  const base = `Unit ${packIndex + 1}`;
  if (packIndex < pepPacks + 1) {
    return base;
  }
  const first = key(slice[0]).charAt(0);
  const last = key(slice[slice.length - 1]).charAt(0);
  return `${base} · ${first}–${last}`;
}

const index = [];
const written = new Set();

packWords.forEach((words, packIndex) => {
  const id = `level-${String(packIndex + 1).padStart(2, '0')}`;
  const names = PACK_NAMES[packIndex];
  const units = [];
  for (let u = 0; u < UNITS_PER_PACK; u++) {
    const slice = words.slice(u * WORDS_PER_UNIT, (u + 1) * WORDS_PER_UNIT);
    if (slice.length !== WORDS_PER_UNIT) {
      fail(`${id} unit ${u + 1} has ${slice.length} words`);
    }
    units.push({ title: unitTitleFor(u, slice), words: slice });
  }
  const pack = { id, nameEn: names[0], nameZh: names[1], units };
  fs.writeFileSync(path.join(OUT_DIR, `library_${String(packIndex + 1).padStart(2, '0')}.json`),
    JSON.stringify(pack, null, 1) + '\n', 'utf8');

  for (const word of words) {
    if (written.has(key(word))) {
      fail(`word appears in two packs: ${word}`);
    }
    written.add(key(word));
  }

  index.push({ id, nameEn: names[0], nameZh: names[1], units: UNITS_PER_PACK, words: words.length });
  console.log(`library_${String(packIndex + 1).padStart(2, '0')}.json  ${names[1]}  ${words.length} 词  首词 ${words[0]}  末词 ${words[words.length - 1]}`);
});

if (written.size !== fullWords.length) {
  fail(`coverage ${written.size} != ${fullWords.length}`);
}

fs.writeFileSync(path.join(OUT_DIR, 'library_packs.json'), JSON.stringify({ packs: index }, null, 1) + '\n', 'utf8');

const total = index.reduce((sum, item) => sum + item.words, 0);
console.log(`\n完成：${index.length} 个词库，合计 ${total} 词，覆盖系统词库 ${written.size} / ${fullWords.length}`);
