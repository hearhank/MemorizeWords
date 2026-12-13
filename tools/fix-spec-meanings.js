#!/usr/bin/env node
// 用在线词典结果修复「词条规范」清单里的英文释义（只改 meaning，不动中文/音标/其他字段）。
//
// 用法：
//   node tools/fix-spec-meanings.js            只检查，打印将要改成什么
//   node tools/fix-spec-meanings.js --write    备份后写入 pep_dictionary.json，并刷新待规范清单
//
// 数据来源：
//   dictionaryapi.dev（单词/常用短语）→ Datamuse（专有名词、多词短语）→ 少数按正确拼写补取
//   全部失败或释义不可信的词保持原样，继续留在待规范清单里。

const fs = require('fs');

const DICT_PATH = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const REVIEW_PATH = 'Words/src/main/resources/rawfile/meaning_review.json';
const BACKUP_DIR = 'tools/dict-backup';
const DEFS_PATH = process.argv.find((a) => a.endsWith('defs.json')) || 'tools/meaning-defs.json';
const DATAMUSE_PATH = process.argv.find((a) => a.endsWith('extra.json')) || 'tools/meaning-defs-extra.json';
const doWrite = process.argv.includes('--write');

// 只有释义本身是「同义词/替代拼写」或国家语境不对、无法给出通用解释的词，保持原样
const SKIP = new Set(['Liberal party', 'upper lip', 'secondary school', 'off duty']);

// 按正确拼写补取的释义（原词条拼写有误，见报告）
const MANUAL = {
  'black smith': 'A person who forges iron and makes things from it.',
  'ground work': 'The foundation or basic parts that support something.',
  'main land': 'The main land mass of a country or continent, as opposed to its islands.',
  'main stream': 'The principal current in a flow, such as a river or flow of air.',
  'trade mark': 'A word, symbol, or phrase used to identify a particular company\u2019s product.',
  'second thought': 'Thinking again about a choice previously made.',
  'colour scheme': 'A combination of 2 or more colors used in aesthetic or practical design.'
};

const norm = (w) => String(w || '').trim().toLowerCase().replace(/\s+/g, ' ');
const flat = (t) => String(t || '').toLowerCase().replace(/[^a-z0-9 ]+/g, ' ').replace(/\s+/g, ' ').trim();

const POS = { n: 'n.', N: 'n.', noun: 'n.', v: 'v.', verb: 'v.', adj: 'a.', adjective: 'a.', adv: 'ad.', adverb: 'ad.', prep: 'prep.', preposition: 'prep.', pronoun: 'pron.', phrase: 'phr.' };

// 首选义项不是本词条要表达的意思时，按原文片段把正确义项提前（不改写措辞）
const PREFER = {
  'grammar school': 'stresses academic',
  'black pepper': 'dried, unripe berries'
};

// 释义文本清洗：去开头语用标签、去「同义词/替代拼写」类空洞解释、压空白
function cleanText(text) {
  let t = String(text || '').replace(/\s+/g, ' ').trim();
  t = t.replace(/^\([^)]{0,40}\)\s*/, '');
  t = t.replace(/^\[[^\]]{0,40}\]\s*/, '');
  return t.trim();
}

const USELESS = /^(synonym of|alternative (form|spelling) of|ellipsis of|clipping of|singular of|plural of|past (tense )?of|used other than|obsolete (form|spelling) of|misspelling of)/i;

function compose(def, word) {
  if (!def) return '';
  const text = cleanText(def.text);
  if (text.length < 8 || USELESS.test(text)) return '';
  const prefix = POS[String(def.pos || '').trim()] || '';
  const meaning = (prefix ? prefix + ' ' : '') + text;
  // 释义是原文照录：超过 100 字符的由上层优先挑更短的候选，实在没有才截断
  if (meaning.length > 100) return '';
  const full = /[.!?…]$/.test(meaning) ? meaning : meaning + '.';
  if (flat(full) === flat(word)) return '';
  if (flat(word).includes(' ') && flat(full).split(' ').filter(Boolean).length < 3) return '';
  return full;
}

// 只取到第一个不在括号内的分号，避免把 "(abbreviation ly; equal to…)" 从中间劈开
function firstClause(text) {
  let depth = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '(' || c === '[') depth++;
    else if (c === ')' || c === ']') depth = Math.max(0, depth - 1);
    else if (c === ';' && depth === 0) return text.slice(0, i).trim();
  }
  return text.trim();
}

function truncate(text, word) {
  const prefix = POS[String(text.pos || '').trim()] || '';
  const meaning0 = (prefix ? prefix + ' ' : '') + cleanText(text.text);
  const clause = firstClause(meaning0);
  let meaning = clause.length >= 30 && clause.length <= 100 ? clause
    : meaning0.slice(0, 96).replace(/[\s,;:]+\S*$/, '').replace(/\([^)]*$/, '').trim() + '…';
  if (!/[.!?…]$/.test(meaning)) meaning += '.';
  if (flat(meaning) === flat(word)) return '';
  return meaning;
}

// 只用首个有效义项：它代表该词的主义；超长就截断，不跳到别的义项（否则会挑到生僻义）
function pick(word, candidates) {
  const valid = [];
  for (const def of candidates) {
    const text = cleanText(def.text);
    if (text.length < 8 || USELESS.test(text)) continue;
    valid.push(def);
  }
  if (valid.length === 0) return '';
  const prefer = PREFER[word];
  let primary = valid[0];
  if (prefer) {
    const hit = valid.find((def) => def.text.includes(prefer));
    if (hit) primary = hit;
  }
  const meaning = compose(primary, word);
  return meaning.length > 0 ? meaning : truncate(primary, word);
}

function stamp() {
  const d = new Date();
  const p = (n) => (n < 10 ? `0${n}` : `${n}`);
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
}

// 与构建脚本同一口径（pronoun 先去掉括号内容，避免 (US) 被当成 us）
function issues(entry) {
  const en = String(entry.meaning || '').trim();
  const r = [];
  if (/[\u4e00-\u9fff]/.test(en)) r.push('cjk');
  const f = flat(en);
  const target = flat(entry.word);
  if (f.length === 0) r.push('empty');
  if (f.length > 0 && f === target) r.push('echo');
  if (/\b(you|your|yours|we|our|ours|us)\b/i.test(en.replace(/\([^)]*\)/g, ' '))) r.push('pronoun');
  if (target.includes(' ') && f.split(' ').filter(Boolean).length < 2) r.push('too-short');
  if (en.length > 100) r.push('too-long');
  return r;
}

const dict = JSON.parse(fs.readFileSync(DICT_PATH, 'utf8'));
const review = JSON.parse(fs.readFileSync(REVIEW_PATH, 'utf8'));
const defs = JSON.parse(fs.readFileSync(DEFS_PATH, 'utf8'));
const datamuse = JSON.parse(fs.readFileSync(DATAMUSE_PATH, 'utf8'));

const byWord = new Map();
for (const e of dict) {
  const k = norm(e.word);
  if (!byWord.has(k)) byWord.set(k, e);
}

const report = { applied: 0, skipped: 0, noEntry: 0, unchanged: 0 };
const kept = [];
const changed = [];
for (const row of review) {
  const entry = byWord.get(norm(row.word));
  if (!entry) { report.noEntry++; kept.push(row); continue; }
  if (SKIP.has(row.word)) { report.skipped++; kept.push(row); continue; }
  let next = '';
  if (MANUAL[row.word]) {
    next = compose({ pos: 'n', text: MANUAL[row.word] }, row.word);
  } else {
    const api = defs.find((r) => norm(r.word) === norm(row.word) && r.status === 200 && r.defs.length > 0);
    const dm = (datamuse[row.word] || []).map((line) => {
      const cut = line.indexOf('\t');
      return { pos: cut > 0 ? line.slice(0, cut) : '', text: cut > 0 ? line.slice(cut + 1) : line };
    });
    // 两个来源都用：API 的释义认不出时（如只写 "Singular of…"）自动落到 Datamuse
    const candidates = (api ? api.defs : []).concat(dm);
    next = pick(row.word, candidates);
  }
  if (next.length === 0) { report.skipped++; kept.push(row); continue; }
  if (next === entry.meaning) { report.unchanged++; kept.push(row); continue; }
  changed.push({ word: row.word, before: entry.meaning, after: next });
  entry.meaning = next;
  report.applied++;
}

// 按修完的词典复算清单：仍有问题的留下，原因按当前实际重写
const nextReview = [];
for (const row of review) {
  const entry = byWord.get(norm(row.word));
  if (!entry) { nextReview.push(row); continue; }
  const now = issues(entry);
  if (now.length > 0) nextReview.push({ word: row.word, reason: now.join(';') });
}

console.log(`清单 ${review.length} 条：改写 ${report.applied}，无可用释义保留 ${report.skipped}，无变化 ${report.unchanged}，词库缺条目 ${report.noEntry}`);
console.log(`复算后清单 ${nextReview.length} 条（原 ${review.length}）`);
console.log('\n--- 改写样例（前 20） ---');
for (const c of changed.slice(0, 20)) console.log(`${c.word}\n  旧：${String(c.before).slice(0, 88)}\n  新：${c.after}`);
console.log('\n--- 仍保留的词 ---');
console.log(nextReview.map((r) => `${r.word}[${r.reason}]`).join('、'));

if (!doWrite) {
  fs.mkdirSync(BACKUP_DIR, { recursive: true });
  fs.writeFileSync('tools/dict-backup/preview-meaning-fix.json', JSON.stringify(changed, null, 1));
  console.log('\n当前为检查模式，未写入。改写预览：tools/dict-backup/preview-meaning-fix.json');
  process.exit(0);
}

fs.mkdirSync(BACKUP_DIR, { recursive: true });
const backup = `${BACKUP_DIR}/pep_dictionary.${stamp()}.json`;
fs.copyFileSync(DICT_PATH, backup);
const tail = fs.readFileSync(DICT_PATH, 'utf8').endsWith('\n') ? '\n' : '';
fs.writeFileSync(DICT_PATH, JSON.stringify(dict, null, 1) + tail);
fs.writeFileSync(REVIEW_PATH, JSON.stringify(nextReview, null, 2) + '\n');
console.log(`\n已备份：${backup}`);
console.log(`已写入：${DICT_PATH}、${REVIEW_PATH}`);