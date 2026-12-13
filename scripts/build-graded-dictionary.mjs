// 以 ECDICT 为基础生成考纲词库（初中 / 高中 / 四级 / 六级 + 常用短语）：
//   rawfile/pep_dictionary.json      内置词典：四类考纲词条 + 柯林斯星级 ≥ 1 的常用短语
//   dictionary_cleanup/ipa_review.csv 音标待规范清单（人工修订用；短语不参与）
//
// 按音标取词不在这里做静态索引：运行时 `PhonemeIndex.wordsForSymbol(state.dictionary, …)`
// 用的就是合并后的有效词典（含用户修改副本与自建词），比构建期快照更准且自动对齐。
//
// 原则：释义与音标原文一字不改。音标只做字符级等价映射（ECDICT 的老写法 → 应用写法），
// 原串完整保留在 phoneticRaw 里，供核对与人工修订。
//
// 用法：node scripts/build-graded-dictionary.mjs <ecdict.csv>

import fs from 'node:fs';
import path from 'node:path';

const RAWFILE = 'Words/src/main/resources/rawfile';
const DICT_PATH = path.join(RAWFILE, 'pep_dictionary.json');
const REVIEW_PATH = 'dictionary_cleanup/ipa_review.csv';
const MEANING_REVIEW_PATH = 'dictionary_cleanup/meaning_review.csv';
const EN_CACHE_PATH = 'dictionary_cleanup/zh_en_cache.json';
const CMU_PATH = 'dictionary_cleanup/cmudict.dict';

const csvPath = process.argv.slice(2).find((a) => !a.startsWith('--'));

function fail(message) {
  console.error('FAILED: ' + message);
  process.exit(1);
}

function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inQuotes) {
      if (c === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += c;
      }
    } else if (c === '"') {
      inQuotes = true;
    } else if (c === ',') {
      row.push(field);
      field = '';
    } else if (c === '\n') {
      row.push(field);
      field = '';
      rows.push(row);
      row = [];
    } else if (c !== '\r') {
      field += c;
    }
  }
  if (field.length > 0 || row.length > 0) {
    row.push(field);
    rows.push(row);
  }
  return rows;
}

// ── 音标：应用侧的符号表，用来判断一条音标能不能被解析 ──────────────
const PHONEME_SOURCE = fs.readFileSync('Words/src/main/ets/data/PhonemeData.ets', 'utf8');
const PHONEME_HEAD = PHONEME_SOURCE.slice(0, PHONEME_SOURCE.indexOf('SORTED_SYMBOLS'));
const SYMBOLS = [...PHONEME_HEAD.matchAll(/symbol: '([^']+)'/g)].map((m) => m[1])
  .sort((a, b) => b.length - a.length);

function isPhonemeSequence(text) {
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && chunk.replace(/g/g, 'ɡ').replace(/:/g, 'ː') === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length === 0) return false;
    i += matched.length;
  }
  return true;
}

// 与 PhonemeData.normalizeNotation 同序：只做写法归一，不改读音判断
function unwrapOptional(text) {
  let out = '';
  let i = 0;
  while (i < text.length) {
    const ch = text.charAt(i);
    if (ch !== '(') {
      out += ch;
      i += 1;
      continue;
    }
    const end = text.indexOf(')', i + 1);
    if (end < 0) {
      out += text.substring(i);
      break;
    }
    const inner = text.substring(i + 1, end).trim();
    if (inner.length > 0 && inner !== 'r' && isPhonemeSequence(inner)) {
      out += inner;
    }
    i = end + 1;
  }
  return out;
}

function appNotation(ipa) {
  return unwrapOptional(ipa)
    .replace(/oʊ/g, 'əʊ').replace(/əu/g, 'əʊ').replace(/ei/g, 'eɪ').replace(/ai/g, 'aɪ')
    .replace(/ʌɪ/g, 'aɪ').replace(/au/g, 'aʊ').replace(/oi/g, 'ɔɪ').replace(/ɔi/g, 'ɔɪ')
    .replace(/ɒɪ/g, 'ɔɪ').replace(/ɔːɪ/g, 'ɔɪ').replace(/ɒ/g, 'ɑː').replace(/iə/g, 'ɪə')
    .replace(/i(?![:ː])/g, 'ɪ').replace(/əː/g, 'ɜː').replace(/aː/g, 'ɑː')
    .replace(/ɑ(?!ː)/g, 'ɑː').replace(/ɛː/g, 'eə').replace(/ɔr/g, 'ɔːr')
    .replace(/ɑr/g, 'ɑːr').replace(/ou/g, 'aʊ').replace(/u(?![:ː])/g, 'uː')
    .replace(/o(?![uʊː])/g, 'əʊ').replace(/ɛ/g, 'e').replace(/ɝ/g, 'ɜː')
    .replace(/ɜ(?!ː)/g, 'ɜː').replace(/y/g, 'j')
    .replace(/ʧ/g, 'tʃ').replace(/ʤ/g, 'dʒ').replace(/ʦ/g, 'ts').replace(/ʣ/g, 'dz')
    .replace(/ʳ/g, '').replace(/\^/g, 'ɡ').replace(/\\\\/g, 'ɜː')
    .replace(/'/g, 'ˈ').replace(/=/g, '').trim();
}

function tokens(ipa) {
  const text = appNotation(ipa).replace(/\//g, '').replace(/g/g, 'ɡ');
  const out = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SYMBOLS) {
      if (text.startsWith(symbol, i)) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      out.push(matched);
      i += matched.length;
      continue;
    }
    const ch = text.charAt(i);
    if (ch !== 'ˈ' && ch !== 'ˌ' && ch !== ' ') {
      out.push(ch);
    }
    i += 1;
  }
  return out;
}

function unparsable(ipa) {
  return tokens(ipa).filter((t) => !SYMBOLS.includes(t));
}

// ECDICT 的老写法 → 应用写法。长音符要在 : → ː 之前处理，否则 ɒ: 会变成 ɑːː
function ecdictNote(raw) {
  return raw
    .replace(/ә/g, 'ə')
    .replace(/є/g, 'e')
    .replace(/ɒ:/g, 'ɔː')
    .replace(/ɔ:/g, 'ɔː')
    .replace(/ә:/g, 'ɜː')
    .replace(/\\+:/g, 'ɜː')
    .replace(/\\+/g, 'ɜː')
    .replace(/'/g, 'ˈ')
    .replace(/,/g, 'ˌ')
    .replace(/\./g, 'ˌ')
    .replace(/:/g, 'ː')
    .replace(/\^/g, 'ɡ')
    .replace(/\s+/g, ' ')
    .trim();
}

// 一格塞了多个读音时只取第一个，其余留在 phoneticRaw 里进待规范清单。
// 逗号可能是次重音（t 'senti,mi:tә(r)），所以只在后面接变体标记时才当分隔符。
function splitReadings(raw) {
  if (/;/.test(raw)) {
    const parts = raw.split(';').map((s) => s.trim()).filter(Boolean);
    if (parts.length > 1) return parts;
  }
  const primes = (raw.match(/'/g) || []).length;
  // 句点开头是次重音（.ækә'demik）；只有恰好一个主重音时，点号是音节间的次重音
  // （semicircle 'semi.sә:kl、congratulation kәn.grætʃә'leiʃәn），不能拆
  const byDot = raw.split('.').map((s) => s.trim());
  if (byDot.length > 1 && byDot[0].length > 0 && primes !== 1) {
    const parts = byDot.filter((s) => s.length > 0);
    if (parts.length > 1) return parts;
  }
  // 逗号后接 - / ' 或变体里带省略号（jjә-,jә-）是并列变体
  const byComma = raw.split(',').map((s) => s.trim());
  if (byComma.length > 1 && (primes > 1 || /^[-']/.test(byComma[1]) || byComma.slice(1).some((s) => s.includes('-')))) {
    const parts = byComma.filter((s) => s.length > 0);
    if (parts.length > 1) return parts;
  }
  return [raw];
}

function firstReading(raw) {
  const parts = splitReadings(raw);
  return parts.length > 0 ? parts[0] : raw;
}

// ── ARPAbet → IPA（美式音标来自 cmudict）─────────────────────────
const ARPABET = {
  AA: 'ɑː', AE: 'æ', AH: 'ʌ', AO: 'ɔː', AW: 'aʊ', AY: 'aɪ',
  B: 'b', CH: 'tʃ', D: 'd', DH: 'ð', EH: 'e', ER: 'ɝ', EY: 'eɪ',
  F: 'f', G: 'ɡ', HH: 'h', IH: 'ɪ', IY: 'iː', JH: 'dʒ', K: 'k',
  L: 'l', M: 'm', N: 'n', NG: 'ŋ', OW: 'oʊ', OY: 'ɔɪ', P: 'p',
  R: 'r', S: 's', SH: 'ʃ', T: 't', TH: 'θ', UH: 'ʊ', UW: 'uː',
  V: 'v', W: 'w', Y: 'j', Z: 'z', ZH: 'ʒ'
};
const VOWEL_HEADS = 'ɑæʌɔaeɛiɪuʊəɝɚo';

function arpabetToIpa(list) {
  const items = [];
  for (const token of list) {
    const m = /^([A-Z]+)([0-2])?$/.exec(token);
    if (!m) continue;
    const base = m[1];
    const stress = m[2];
    let symbol = ARPABET[base];
    if (symbol === undefined) continue;
    if (base === 'AH' && stress === '0') symbol = 'ə';
    if (base === 'ER' && stress === '0') symbol = 'ɚ';
    items.push({ symbol, stress: stress === '1' ? 1 : stress === '2' ? 2 : 0 });
  }
  const parts = items.map((it) => it.symbol);
  for (let i = 0; i < items.length; i++) {
    if (items[i].stress === 0) continue;
    // 重音标在整个音节之前：friend 的 ˈ 要落在 f 上，不是 r 上
    let at = i;
    while (at > 0 && !VOWEL_HEADS.includes(items[at - 1].symbol[0])) at -= 1;
    parts[at] = (items[i].stress === 1 ? 'ˈ' : 'ˌ') + parts[at];
  }
  return parts.join('');
}

function loadCmudict(file) {
  const map = new Map();
  if (!fs.existsSync(file)) return map;
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    if (!line || line.startsWith(';;;')) continue;
    const parts = line.trim().split(/\s+/);
    if (parts.length < 2) continue;
    const word = parts[0].toLowerCase();
    if (/\(\d+\)$/.test(word)) continue;
    if (!map.has(word)) map.set(word, parts.slice(1));
  }
  return map;
}

// ── 释义与词性 ──────────────────────────────────────────────────
// ECDICT 释义里用字面量 \n 分段，卡片按单行渲染，折成 ; 分隔（只改格式，不改文字）
function oneLine(text) {
  return text.replace(/\\r\\n|\\n|\\r/g, '\n').replace(/\r\n|\r|\n/g, '; ').trim();
}

const POS_PREFIX = /^\s*(abbr|adj|adv|aux|art|conj|int|num|prep|pron|pref|suf|vi|vt|ad|a|n|v)\./i;
const POS_NORMAL = { a: 'adj.', ad: 'adv.' };

function posOf(translation) {
  const m = POS_PREFIX.exec(translation);
  if (!m) return '';
  const raw = m[1].toLowerCase();
  if (POS_NORMAL[raw] !== undefined) return POS_NORMAL[raw];
  return raw + '.';
}

function intOf(value) {
  const n = parseInt(value, 10);
  return Number.isFinite(n) ? n : 0;
}

// ── 主流程 ──────────────────────────────────────────────────────
if (!csvPath) {
  fail('usage: node scripts/build-graded-dictionary.mjs <ecdict.csv>');
}
if (!fs.existsSync(csvPath)) {
  fail(`csv not found: ${csvPath}`);
}

const rows = parseCsv(fs.readFileSync(csvPath, 'utf8'));
const header = rows[0].map((h) => h.trim());
const col = (name) => header.indexOf(name);
for (const name of ['word', 'phonetic', 'definition', 'translation', 'tag', 'bnc', 'frq', 'exchange']) {
  if (col(name) < 0) fail(`csv 缺少列: ${name}`);
}

const cmu = loadCmudict(CMU_PATH);
const entries = [];
const seen = new Set();
let duplicate = 0;
// 只导这四类考纲词；考研/托福/雅思/GRE 不进系统词典
const LEVEL_ORDER = ['zk', 'gk', 'cet4', 'cet6'];
const LEVEL_SET = new Set(LEVEL_ORDER);

for (let r = 1; r < rows.length; r++) {
  const cells = rows[r];
  if (cells.length < header.length) continue;
  const word = (cells[col('word')] || '').trim();
  if (word.length === 0) continue;
  const key = word.toLowerCase();
  if (seen.has(key)) {
    duplicate += 1;
    continue;
  }
  const tags = (cells[col('tag')] || '').trim().split(/\s+/).filter(Boolean);
  const kept = tags.filter((t) => LEVEL_SET.has(t));
  const translation = (cells[col('translation')] || '').trim();
  const definition = (cells[col('definition')] || '').trim();
  const collins = (cells[col('collins')] || '').trim();
  let level = '';
  if (kept.length > 0) {
    // 同时属于多个级别时归入最低的一级，避免一个词跨库重复
    level = LEVEL_ORDER.find((t) => kept.includes(t));
  } else if (/\s/.test(word)) {
    // 短语没有考纲标签，也没有词频，只能用柯林斯星级判「常用」
    if (intOf(collins) < 1 || translation.length === 0) continue;
    level = 'phrase';
  } else {
    continue;
  }
  seen.add(key);

  const phoneticRaw = (cells[col('phonetic')] || '').trim();
  const ipa = phoneticRaw.length > 0 ? `/${ecdictNote(firstReading(phoneticRaw))}/` : '';
  const usTokens = cmu.get(key);
  const ipaUs = usTokens === undefined ? '' : `/${arpabetToIpa(usTokens)}/`;

  entries.push({
    word,
    ipa,
    ipaUs,
    phoneticRaw,
    pos: posOf(translation),
    level,
    tags: kept,
    meaningCn: oneLine(translation),
    meaning: oneLine(definition),
    exchange: (cells[col('exchange')] || '').trim(),
    collins,
    oxford: (cells[col('oxford')] || '').trim(),
    bnc: intOf(cells[col('bnc')]),
    frq: intOf(cells[col('frq')]),
    example: '',
    builtin: true
  });
}

if (entries.length === 0) fail('没有筛到任何考纲词条');
entries.sort((a, b) => (a.word.toLowerCase() < b.word.toLowerCase() ? -1 : 1));

// ── 短语音标：短语自身没有 phonetic 字段，用组成词的音标拼接 ──────
const wordIpa = new Map();
for (const e of entries) {
  if (e.level !== 'phrase' && e.ipa.length > 0) {
    wordIpa.set(e.word.toLowerCase(), e);
  }
}
let composedPhraseIpa = 0;
for (const e of entries) {
  if (e.level !== 'phrase') continue;
  const parts = e.word.toLowerCase().split(/\s+/).filter(Boolean);
  if (parts.length === 0) continue;
  const uk = [];
  const us = [];
  let ok = true;
  let okUs = true;
  for (const part of parts) {
    const comp = wordIpa.get(part);
    if (comp === undefined) {
      ok = false;
      break;
    }
    uk.push(comp.ipa.replace(/\//g, ''));
    if (comp.ipaUs.length > 0) {
      us.push(comp.ipaUs.replace(/\//g, ''));
    } else {
      okUs = false;
    }
  }
  if (!ok) continue;
  e.ipa = `/${uk.join('')}/`;
  e.phoneticRaw = e.ipa;
  if (okUs) e.ipaUs = `/${us.join('')}/`;
  composedPhraseIpa += 1;
}

// 只有中文释义的词条：用抓好的机器翻译补英文（抓取见 fetch-english-meanings.mjs，
// 构建时不联网；短语普遍只有中文释义，缺了卡片就是 N/A）
const enCache = fs.existsSync(EN_CACHE_PATH)
  ? JSON.parse(fs.readFileSync(EN_CACHE_PATH, 'utf8'))
  : {};
let filledEnglish = 0;
const translated = new Set();
for (const e of entries) {
  if (e.meaning.length > 0) continue;
  const cached = enCache[e.word];
  if (cached === undefined || typeof cached.en !== 'string' || cached.en.length === 0) continue;
  e.meaning = oneLine(cached.en);
  translated.add(e.word);
  filledEnglish += 1;
}

// 机翻质量不可控：把可疑结果写成清单，后续在「词条规范」里人工润色
function meaningIssues(entry) {
  const en = entry.meaning.trim();
  const reasons = [];
  if (/[\u4e00-\u9fff]/.test(en)) reasons.push('cjk');
  const plain = (text) => text.toLowerCase().replace(/[^a-z0-9 ]+/g, ' ').replace(/\s+/g, ' ').trim();
  const flat = plain(en);
  const target = plain(entry.word);
  if (flat.length === 0) reasons.push('empty');
  if (flat.length > 0 && flat === target) reasons.push('echo');
  // 先去掉括号内容再判人称代词，避免 "(US)" 被当成 us 误报
  if (/\b(you|your|yours|we|our|ours|us)\b/i.test(en.replace(/\([^)]*\)/g, ' '))) reasons.push('pronoun');
  if (target.includes(' ') && flat.split(' ').filter(Boolean).length < 2) reasons.push('too-short');
  if (en.length > 100) reasons.push('too-long');
  return reasons;
}

// ── 待规范清单 ──────────────────────────────────────────────────
const review = [];
for (const e of entries) {
  // 短语没有自带音标，拼不出来的不该进待规范清单
  if (e.level === 'phrase') continue;
  const reasons = [];
  if (e.phoneticRaw.length === 0) reasons.push('no-phonetic');
  else {
    if (splitReadings(e.phoneticRaw).length > 1) reasons.push('multi-reading');
    const bad = [...new Set(unparsable(e.ipa))];
    if (bad.length > 0) reasons.push(`unparsable:${bad.join('')}`);
  }
  if (e.ipaUs.length === 0) reasons.push('no-us');
  if (reasons.length > 0) review.push({ entry: e, reasons });
}

function csvCell(value) {
  const text = String(value);
  if (/[",\n]/.test(text)) return `"${text.replace(/"/g, '""')}"`;
  return text;
}

fs.mkdirSync(path.dirname(REVIEW_PATH), { recursive: true });
const reviewLines = ['word,level,phoneticRaw,ipa,ipaUs,reason'];
for (const item of review) {
  reviewLines.push([
    item.entry.word,
    item.entry.level,
    item.entry.phoneticRaw,
    item.entry.ipa,
    item.entry.ipaUs,
    item.reasons.join(';')
  ].map(csvCell).join(','));
}
fs.writeFileSync(REVIEW_PATH, reviewLines.join('\n') + '\n', 'utf8');

// ── 机翻英文释义待润色清单 ────────────────────────────────
const meaningReview = [];
for (const e of entries) {
  if (!translated.has(e.word)) continue;
  const issues = meaningIssues(e);
  if (issues.length > 0) meaningReview.push({ entry: e, reasons: issues });
}
fs.mkdirSync(path.dirname(MEANING_REVIEW_PATH), { recursive: true });
const meaningLines = ['word,level,meaningEn,meaningCn,reason'];
for (const item of meaningReview) {
  meaningLines.push([
    item.entry.word,
    item.entry.level,
    item.entry.meaning,
    item.entry.meaningCn,
    item.reasons.join(';')
  ].map(csvCell).join(','));
}
fs.writeFileSync(MEANING_REVIEW_PATH, meaningLines.join('\n') + '\n', 'utf8');

// 同一份清单也给 App：启动时并入「词条规范」队列，供人工润色
const seedPath = path.join(RAWFILE, 'meaning_review.json');
const seedRows = meaningReview.map((item) => ({ word: item.entry.word, reason: item.reasons.join(';') }));
fs.writeFileSync(seedPath, JSON.stringify(seedRows, null, 1) + '\n', 'utf8');

// ── 词典 ────────────────────────────────────────────────────────
fs.writeFileSync(DICT_PATH, JSON.stringify(entries, null, 1) + '\n', 'utf8');

const bytes = fs.statSync(DICT_PATH).size;
const counts = { zk: 0, gk: 0, cet4: 0, cet6: 0, phrase: 0, noIpa: 0, noUs: 0, noPos: 0 };
for (const e of entries) {
  if (e.level === 'zk') counts.zk += 1;
  else if (e.level === 'gk') counts.gk += 1;
  else if (e.level === 'cet4') counts.cet4 += 1;
  else if (e.level === 'cet6') counts.cet6 += 1;
  else counts.phrase += 1;
  if (e.ipa.length === 0) counts.noIpa += 1;
  if (e.ipaUs.length === 0) counts.noUs += 1;
  if (e.pos.length === 0) counts.noPos += 1;
}
const reasonCount = {};
for (const item of review) {
  for (const reason of item.reasons) {
    const key = reason.startsWith('unparsable') ? 'unparsable' : reason;
    reasonCount[key] = (reasonCount[key] || 0) + 1;
  }
}

console.log(JSON.stringify({
  csv: path.basename(csvPath),
  entries: entries.length,
  duplicateSkipped: duplicate,
  zk: counts.zk,
  gk: counts.gk,
  cet4: counts.cet4,
  cet6: counts.cet6,
  phrase: counts.phrase,
  phraseWithIpa: composedPhraseIpa,
  translatedEnglish: filledEnglish,
  meaningReviewRows: meaningReview.length,
  noPhonetic: counts.noIpa,
  noUs: counts.noUs,
  noPos: counts.noPos,
  reviewRows: review.length,
  reviewReasons: reasonCount,
  dictMB: +(bytes / 1024 / 1024).toFixed(2)
}, null, 2));
