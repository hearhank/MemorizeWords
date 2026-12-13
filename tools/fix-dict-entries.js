#!/usr/bin/env node
// 把系统词库里的错拼词条改正：重复的直接删（已有正确拼写条目）、非重复的改名，
// 同时补齐 4 条没有可靠释义的词，并同步随包词书里的词。
//
// 用法：
//   node tools/fix-dict-entries.js            只检查
//   node tools/fix-dict-entries.js --write    备份后写入

const fs = require('fs');
const path = require('path');

const RAWFILE = 'Words/src/main/resources/rawfile';
const DICT_PATH = path.join(RAWFILE, 'pep_dictionary.json');
const BACKUP_DIR = 'tools/dict-backup';
const doWrite = process.argv.includes('--write');

// 已有正确拼写的同名条目，错拼的那条直接删掉
const DROP = ['black smith', 'main land', 'trade mark'];

// 没有同名正确条目，改拼写并同步音标（Cambridge）
const RENAME = {
  'main stream': { word: 'mainstream', ipa: '/ˈmeɪnstriːm/', ipaUs: '/ˈmeɪnstriːm/' },
  'ground work': { word: 'groundwork', ipa: '/ˈɡraʊndwɜːk/', ipaUs: '/ˈɡraʊndwɝːk/' }
};

// 释义（Cambridge 原话或按原话压缩），以及顺带修正的音标
const PATCH = {
  mainstream: { meaning: 'n. The principal current in a flow, such as a river or flow of air.' },
  groundwork: { meaning: 'n. Work that is done as a preparation for work that will be done later.' },
  'off duty': { meaning: 'a. (Of police officers, doctors, guards, etc.) not working; free from duty.', ipa: '/ˌɒfˈdjuːti/', ipaUs: '/ˌɑːfˈduːti/' },
  'upper lip': { meaning: 'n. The upper of the two lips.' },
  'secondary school': { meaning: 'n. A school for children between the ages of about 11 and 18.' },
  'Liberal party': { meaning: 'n. A political party that supports liberal policies.' }
};

// 随包词书里的引用同步改成正确拼写
const WORD_MAP = {
  'black smith': 'blacksmith',
  'main land': 'mainland',
  'trade mark': 'trademark',
  'main stream': 'mainstream',
  'ground work': 'groundwork'
};

const norm = (w) => String(w || '').trim().toLowerCase().replace(/\s+/g, ' ');

function stamp() {
  const d = new Date();
  const p = (n) => (n < 10 ? `0${n}` : `${n}`);
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
}

const dict = JSON.parse(fs.readFileSync(DICT_PATH, 'utf8'));
const patchByKey = new Map();
for (const key of Object.keys(PATCH)) {
  patchByKey.set(norm(key), PATCH[key]);
}
const before = dict.length;
const dropped = [];
const renamed = [];
const next = [];
for (const entry of dict) {
  const key = norm(entry.word);
  if (DROP.includes(key)) {
    dropped.push(entry.word);
    continue;
  }
  const target = RENAME[key];
  if (target !== undefined) {
    renamed.push(`${entry.word} → ${target.word}`);
    entry.word = target.word;
    entry.ipa = target.ipa;
    entry.ipaUs = target.ipaUs;
  }
  const patch = patchByKey.get(norm(entry.word));
  if (patch !== undefined) {
    if (patch.meaning !== undefined) entry.meaning = patch.meaning;
    if (patch.ipa !== undefined) entry.ipa = patch.ipa;
    if (patch.ipaUs !== undefined) entry.ipaUs = patch.ipaUs;
  }
  next.push(entry);
}

// 重名检查
const seen = new Map();
for (const entry of next) {
  const key = norm(entry.word);
  seen.set(key, (seen.get(key) || 0) + 1);
}
const dup = [...seen.entries()].filter(([, n]) => n > 1).map(([k]) => k);

// 随包词书同步
const libraryFiles = fs.readdirSync(RAWFILE).filter((f) => /^library_\d+\.json$/.test(f));
const libraryEdits = [];
for (const file of libraryFiles) {
  const full = path.join(RAWFILE, file);
  const text = fs.readFileSync(full, 'utf8');
  let replaced = text;
  for (const key of Object.keys(WORD_MAP)) {
    const from = `"${key}"`;
    if (replaced.includes(from)) {
      replaced = replaced.split(from).join(`"${WORD_MAP[key]}"`);
      libraryEdits.push(`${file}: "${key}" → "${WORD_MAP[key]}"`);
    }
  }
  if (replaced !== text) {
    if (doWrite) {
      fs.mkdirSync(BACKUP_DIR, { recursive: true });
      fs.copyFileSync(full, path.join(BACKUP_DIR, `${path.basename(file, '.json')}.${stamp()}.json`));
      fs.writeFileSync(full, replaced);
    }
  }
}

console.log(`词库 ${before} → ${next.length} 条`);
console.log(`删除重复错拼：${dropped.join('、') || '无'}`);
console.log(`改拼写：${renamed.join('、') || '无'}`);
console.log(`补释义/音标：${Object.keys(PATCH).length} 条`);
console.log(`重名检查：${dup.length === 0 ? '通过' : '发现重复 ' + dup.join('、')}`);
console.log(`随包词书改动：${libraryEdits.length === 0 ? '无' : '\n  ' + libraryEdits.join('\n  ')}`);

if (dup.length > 0) {
  console.error('存在重名，已中止写入');
  process.exit(1);
}
if (!doWrite) {
  console.log('\n当前为检查模式，未写入。确认后加 --write。');
  process.exit(0);
}

fs.mkdirSync(BACKUP_DIR, { recursive: true });
const backup = path.join(BACKUP_DIR, `pep_dictionary.${stamp()}.json`);
fs.copyFileSync(DICT_PATH, backup);
const tail = fs.readFileSync(DICT_PATH, 'utf8').endsWith('\n') ? '\n' : '';
fs.writeFileSync(DICT_PATH, JSON.stringify(next, null, 1) + tail);
console.log(`\n已备份：${backup}`);
console.log(`已写入：${DICT_PATH}`);
if (libraryEdits.length > 0) console.log(`已写入：${libraryFiles.join('、')}`);