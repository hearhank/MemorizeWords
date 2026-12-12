// 一键把有道候选数据转移进系统内置词库：
//   1. youdao_updates.json 里「六项信息齐全」的词写入 rawfile/pep_dictionary.json
//      （ipa / ipaUs / phoneticRaw / pos / meaning / meaningCn / example 七项；
//       柯林斯星级、bnc、frq、exchange、level、tags 等元数据一律保持原样）
//   2. 抓取失败的词补进 dictionary_cleanup/ipa_review.csv，理由标 youdao-failed，
//      留给人工在「词条规范」里处理
//   3. 音标变了，例词索引必须重建：调用 scripts/build-phoneme-index.py
//
// 注意：build-graded-dictionary.mjs 会从 ECDICT 整份重建词典与待规范清单，
// 重跑它会把这里的更新和 youdao-failed 标注一起覆盖掉。
//
// 用法：node scripts/apply-youdao-updates.mjs [--dry-run]
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const DICT_PATH = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const UPDATES_PATH = 'dictionary_cleanup/youdao_updates.json';
const REPORT_PATH = 'dictionary_cleanup/youdao_update_report.csv';
const REVIEW_PATH = 'dictionary_cleanup/ipa_review.csv';
const PHONEME_INDEX_SCRIPT = 'scripts/build-phoneme-index.py';
const CONTENT_FIELDS = ['ipa', 'ipaUs', 'phoneticRaw', 'pos', 'meaning', 'meaningCn', 'example'];
// 「完整信息」的口径：这六项都得有值，缺一项就不迁移
const REQUIRED_FIELDS = ['ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example'];
const YOUDAO_FAILED = 'youdao-failed';

const dryRun = process.argv.includes('--dry-run');

function fail(message) {
  console.error(`FAILED: ${message}`);
  process.exit(1);
}

function readJson(file) {
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

function filled(value) {
  return typeof value === 'string' && value.trim().length > 0;
}

const dictionary = readJson(DICT_PATH);
if (!Array.isArray(dictionary)) {
  fail(`词库不是数组：${DICT_PATH}`);
}
const updates = readJson(UPDATES_PATH);
if (!updates || typeof updates.words !== 'object') {
  fail(`候选文件结构不对：${UPDATES_PATH}`);
}

const byWord = new Map();
for (const entry of dictionary) {
  byWord.set(String(entry.word).toLowerCase(), entry);
}

const applied = [];
const incomplete = [];
const missing = [];
for (const key of Object.keys(updates.words)) {
  const update = updates.words[key];
  const entry = byWord.get(key);
  if (entry === undefined) {
    missing.push(String(update.word));
    continue;
  }
  const absent = REQUIRED_FIELDS.filter((field) => !filled(update[field]));
  if (absent.length > 0) {
    incomplete.push({ word: entry.word, absent: absent });
    continue;
  }
  applied.push({ entry: entry, update: update });
}

console.log(`候选 ${Object.keys(updates.words).length} 条：可迁移 ${applied.length}，` +
  `信息不全 ${incomplete.length}，词库无此词 ${missing.length}`);
for (const item of incomplete.slice(0, 8)) {
  console.log(`  信息不全：${item.word}（缺 ${item.absent.join('/')}）`);
}
if (incomplete.length > 8) {
  console.log(`  …另有 ${incomplete.length - 8} 条信息不全`);
}
for (const word of missing.slice(0, 8)) {
  console.log(`  词库无此词：${word}`);
}

if (dryRun) {
  console.log('DRY-RUN：未写入任何文件');
  process.exit(0);
}

// ── 写回词库 ────────────────────────────────────────────────────
let touched = 0;
for (const item of applied) {
  for (const field of CONTENT_FIELDS) {
    if (typeof item.update[field] === 'string' && item.update[field].length > 0) {
      item.entry[field] = item.update[field];
    }
  }
  touched += 1;
}
fs.writeFileSync(DICT_PATH, `${JSON.stringify(dictionary, null, 1)}\n`, 'utf8');
console.log(`已写入 ${DICT_PATH}：${touched} 条，词典共 ${dictionary.length} 条`);

// ── 失败词补进待规范清单 ─────────────────────────────────────────
function parseReportFailures() {
  const failures = [];
  if (!fs.existsSync(REPORT_PATH)) {
    return failures;
  }
  const lines = fs.readFileSync(REPORT_PATH, 'utf8').split(/\r?\n/);
  for (let i = 1; i < lines.length; i++) {
    const cells = splitCsv(lines[i]);
    if (cells.length < 4) {
      continue;
    }
    if (cells[2] === 'failed' && cells[3] === 'text') {
      failures.push({ word: cells[0], reason: cells[6] || '' });
    }
  }
  return failures;
}

function splitCsv(line) {
  const cells = [];
  let cell = '';
  let quoted = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line.charAt(i);
    if (quoted) {
      if (ch === '"') {
        if (line.charAt(i + 1) === '"') {
          cell += '"';
          i += 1;
        } else {
          quoted = false;
        }
      } else {
        cell += ch;
      }
    } else if (ch === '"') {
      quoted = true;
    } else if (ch === ',') {
      cells.push(cell);
      cell = '';
    } else {
      cell += ch;
    }
  }
  cells.push(cell);
  return cells;
}

function csvCell(value) {
  const text = value === undefined || value === null ? '' : String(value);
  return /[",\r\n]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

const failures = parseReportFailures();
if (failures.length > 0 && fs.existsSync(REVIEW_PATH)) {
  const lines = fs.readFileSync(REVIEW_PATH, 'utf8').split(/\r?\n/);
  const header = lines.length > 0 ? lines[0] : 'word,level,phoneticRaw,ipa,ipaUs,reason';
  const rows = [];
  const indexOf = new Map();
  for (let i = 1; i < lines.length; i++) {
    if (lines[i].trim().length === 0) {
      continue;
    }
    const cells = splitCsv(lines[i]);
    indexOf.set(String(cells[0]).toLowerCase(), rows.length);
    rows.push(cells);
  }
  let added = 0;
  let marked = 0;
  for (const failure of failures) {
    const key = failure.word.toLowerCase();
    const found = indexOf.get(key);
    if (found !== undefined) {
      const row = rows[found];
      while (row.length < 6) {
        row.push('');
      }
      const reasons = row[5].length > 0 ? row[5].split(';') : [];
      if (!reasons.includes(YOUDAO_FAILED)) {
        reasons.push(YOUDAO_FAILED);
        row[5] = reasons.join(';');
        marked += 1;
      }
      continue;
    }
    const entry = byWord.get(key);
    if (entry === undefined) {
      continue;
    }
    rows.push([
      entry.word,
      entry.level || '',
      entry.phoneticRaw || '',
      entry.ipa || '',
      entry.ipaUs || '',
      YOUDAO_FAILED
    ]);
    indexOf.set(key, rows.length - 1);
    added += 1;
  }
  const out = [header];
  for (const row of rows) {
    out.push(row.map(csvCell).join(','));
  }
  fs.writeFileSync(REVIEW_PATH, `${out.join('\n')}\n`, 'utf8');
  console.log(`待规范清单：新增 ${added} 条，补标 ${marked} 条（${REVIEW_PATH}）`);
}

// ── 重建音标例词索引 ─────────────────────────────────────────────
const result = spawnSync('python', [PHONEME_INDEX_SCRIPT], { stdio: 'inherit' });
if (result.error !== undefined && result.error !== null) {
  console.error(`WARN 未能执行 ${PHONEME_INDEX_SCRIPT}：${result.error.message}`);
  console.error('音标已变，请手动执行：python ' + PHONEME_INDEX_SCRIPT);
} else if (result.status !== 0) {
  console.error(`WARN ${PHONEME_INDEX_SCRIPT} 退出码 ${result.status}，请检查后手动重跑`);
} else {
  console.log('音标例词索引已重建');
}
