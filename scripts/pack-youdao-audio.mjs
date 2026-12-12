// 把 dictionary_cleanup/youdao_audio 里下载好的真人发音复制进 rawfile/words，
// 并按词库现有词条重建 audio-words.json 清单，让 App 走「随包录音」而不是 TTS。
// 用法：node scripts/pack-youdao-audio.mjs
import fs from 'node:fs';
import path from 'node:path';

const ROOT = process.cwd();
const DICT = path.join(ROOT, 'Words/src/main/resources/rawfile/pep_dictionary.json');
const SRC = path.join(ROOT, 'dictionary_cleanup/youdao_audio');
const OUT = path.join(ROOT, 'Words/src/main/resources/rawfile/words');
const MANIFEST = path.join(OUT, 'audio-words.json');

// 与 ArkTS 侧 normWord 保持一致：折叠空白 + 去首尾空格 + 小写
const norm = (w) => w.replace(/\s+/g, ' ').trim().toLowerCase();
// 文件名与词条对不上标点差异（according to / according_to），比对时只留字母数字
const compact = (w) => w.toLowerCase().replace(/[^a-z0-9]/g, '');

if (!fs.existsSync(SRC)) {
  console.error(`missing source dir: ${SRC}`);
  process.exit(1);
}

const dict = JSON.parse(fs.readFileSync(DICT, 'utf8'));
const wordByCompact = new Map();
for (const entry of dict) {
  if (!entry || typeof entry.word !== 'string') continue;
  const word = entry.word.trim();
  const key = compact(word);
  if (key.length === 0) continue;
  if (!wordByCompact.has(key)) wordByCompact.set(key, word);
}

const rawManifest = fs.readFileSync(MANIFEST, 'utf8');
const existing = JSON.parse(rawManifest);
const rows = new Map();
for (const row of existing) {
  if (!row || typeof row.w !== 'string') continue;
  rows.set(norm(row.w), { w: row.w, us: row.us || '', uk: row.uk || '' });
}

let copied = 0;
let bytes = 0;
let skipped = 0;
const unmatched = [];
// key 是 normWord 后的词，值是这次复制进来的最新文件名
const found = new Map();

for (const name of fs.readdirSync(SRC)) {
  const hit = /^(uk|us)_(.+)\.(mp3|wav)$/.exec(name);
  if (hit === null) {
    unmatched.push(name);
    continue;
  }
  const accent = hit[1];
  const word = wordByCompact.get(compact(hit[2]));
  if (word === undefined) {
    skipped += 1;
    if (unmatched.length < 20) unmatched.push(name);
    continue;
  }
  const dest = path.join(OUT, name);
  fs.copyFileSync(path.join(SRC, name), dest);
  copied += 1;
  bytes += fs.statSync(dest).size;
  const key = norm(word);
  const slot = found.get(key) || { w: word, us: '', uk: '' };
  if (accent === 'us') {
    slot.us = name;
  } else {
    slot.uk = name;
  }
  found.set(key, slot);
}

for (const [key, slot] of found) {
  const prev = rows.get(key);
  rows.set(key, {
    w: slot.w,
    us: slot.us.length > 0 ? slot.us : (prev ? prev.us : ''),
    uk: slot.uk.length > 0 ? slot.uk : (prev ? prev.uk : '')
  });
}

const list = Array.from(rows.values()).sort((a, b) => a.w.localeCompare(b.w));
const pretty = rawManifest.includes('\n');
fs.writeFileSync(MANIFEST, pretty ? JSON.stringify(list, null, 2) : JSON.stringify(list));

// 清掉清单没引用的旧录音（早期 词-us.mp3 命名那批），避免打不进 App 的死文件
const referenced = new Set(['audio-words.json']);
for (const row of list) {
  if (row.us.length > 0) referenced.add(row.us);
  if (row.uk.length > 0) referenced.add(row.uk);
}
let removed = 0;
let removedBytes = 0;
for (const name of fs.readdirSync(OUT)) {
  if (referenced.has(name)) continue;
  const full = path.join(OUT, name);
  const stat = fs.statSync(full);
  if (!stat.isFile()) continue;
  fs.unlinkSync(full);
  removed += 1;
  removedBytes += stat.size;
}

console.log(`copied files: ${copied}`);
console.log(`copied size: ${(bytes / 1024 / 1024).toFixed(1)} MB`);
console.log(`linked words: ${found.size}`);
console.log(`manifest rows: ${list.length}`);
console.log(`skipped (not in dictionary): ${skipped}`);
console.log(`removed unreferenced: ${removed} (${(removedBytes / 1024 / 1024).toFixed(1)} MB)`);
if (unmatched.length > 0) {
  console.log(`unmatched sample: ${unmatched.slice(0, 10).join(', ')}`);
}
