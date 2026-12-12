// 从有道词典抓取考纲词（初中 / 高中 / 四级 / 六级）的英式音标、美式音标、词性、
// 英文释义、中文释义与例句，并下载英美发音，全部落到 dictionary_cleanup/ 下：
//   youdao_updates.json       与现有词条有差异的候选更新（按小写原词索引，转移脚本的输入）
//   youdao_update_report.csv  本次每条词的状态：updated / unchanged / failed / audio-failed
//   youdao_audio/             uk_<word>.mp3、us_<word>.mp3
//   youdao_audio_index.json   词 -> 音频文件名
//
// 不改 Words/src/main/resources/rawfile/pep_dictionary.json：转移由另一个脚本负责。
// 原则：有道有值才覆盖这 6 个字段，柯林斯星级 / bnc / frq / exchange 等元数据一律不动；
// 音标复用 build-graded-dictionary.mjs 的 appNotation()，有道原串留在 phoneticRaw。
// 人工修订名单（ipa_review.csv / meaning_review.csv）里的词也照常重抓：
// 名单只用于人工复核，不能在抓取阶段跳过，否则这些词永远拿不到有道的新数据。
//
// 用法：node scripts/fetch-youdao-dictionary.mjs [--limit 20] [--delay 500]
//        [--audio-delay 250] [--no-audio] [--force]
import fs from 'node:fs';
import path from 'node:path';

const DICT_PATH = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const OUT_PATH = 'dictionary_cleanup/youdao_updates.json';
const REPORT_PATH = 'dictionary_cleanup/youdao_update_report.csv';
const AUDIO_DIR = 'dictionary_cleanup/youdao_audio';
const AUDIO_INDEX_PATH = 'dictionary_cleanup/youdao_audio_index.json';
const API_URL = 'https://dict.youdao.com/jsonapi?q=';
const VOICE_URL = 'https://dict.youdao.com/dictvoice';
const USER_AGENT = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Memorize dictionary fetcher';
// 考纲分级：只处理带这四类标签的词条，短语（level=phrase、tags 为空）不抓
const SCOPE_TAGS = ['zk', 'gk', 'cet4', 'cet6'];
const TARGET_FIELDS = ['ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example'];
const MIN_AUDIO_BYTES = 1024;
const SAVE_EVERY = 50;
const TIMEOUT_MS = 15000;

const argv = process.argv.slice(2);

function argValue(name, fallback) {
  const index = argv.indexOf(name);
  if (index < 0 || index + 1 >= argv.length) {
    return fallback;
  }
  return argv[index + 1];
}

const limit = Number(argValue('--limit', '0')) || 0;
const delay = Number(argValue('--delay', '500'));
const audioDelay = Number(argValue('--audio-delay', '250'));
const withAudio = !argv.includes('--no-audio');
const force = argv.includes('--force');
const retries = Number(argValue('--retries', '3')) || 3;

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function readJson(file, fallback) {
  if (!fs.existsSync(file)) {
    return fallback;
  }
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (error) {
    console.warn(`WARN 无法解析 ${file}，按空文件处理：${error.message}`);
    return fallback;
  }
}

function writeJson(file, value) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, `${JSON.stringify(value, null, 1)}\n`, 'utf8');
}

// ── 音标归一：与 build-graded-dictionary.mjs 同一套字符映射 ─────────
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
    if (matched.length === 0) {
      return false;
    }
    i += matched.length;
  }
  return true;
}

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

// 有道返回的音标 -> 应用写法。多读音用 ';' 并列（ability: əˈbɪləti; əˈbɪlɪti），
// 取第一条能通过符号表校验的；全都校验不过就留旧值，宁可不动也不写入脏音标。
function phoneOf(raw, fallback) {
  const text = (raw || '').trim().replace(/^\/+|\/+$/g, '').replace(/\./g, '');
  if (text.length === 0) {
    return fallback;
  }
  for (const reading of text.split(';')) {
    const normalized = appNotation(reading.trim());
    const probe = normalized.replace(/[ˈˌ/]/g, '');
    if (probe.length > 0 && isPhonemeSequence(probe)) {
      return `/${normalized}/`;
    }
  }
  return fallback;
}

// ── 有道 jsonapi 字段抽取 ─────────────────────────────────────────
function textOf(value) {
  if (typeof value === 'string') {
    return value.trim();
  }
  if (Array.isArray(value)) {
    const parts = [];
    for (const item of value) {
      if (typeof item === 'string' && item.trim().length > 0) {
        parts.push(item.trim());
      }
    }
    return parts.join(' ');
  }
  return '';
}

function singleLine(text) {
  return text.replace(/\s*[\r\n]+\s*/g, ' ').replace(/\s{2,}/g, ' ').trim();
}

function ecWordOf(root) {
  if (!root || !root.ec || !root.ec.word) {
    return undefined;
  }
  return Array.isArray(root.ec.word) ? root.ec.word[0] : root.ec.word;
}

function eeWordsOf(root) {
  if (!root || !root.ee || !root.ee.word) {
    return [];
  }
  return Array.isArray(root.ee.word) ? root.ee.word : [root.ee.word];
}

function cnLinesOf(ecWord) {
  const lines = [];
  if (!ecWord || !ecWord.trs) {
    return lines;
  }
  for (const group of ecWord.trs) {
    if (!group.tr) {
      continue;
    }
    for (const tr of group.tr) {
      const line = tr && tr.l ? singleLine(textOf(tr.l.i)) : '';
      if (line.length > 0) {
        lines.push(line);
      }
    }
  }
  return lines;
}

function enMeaningOf(root) {
  const lines = [];
  for (const word of eeWordsOf(root)) {
    if (!word || !word.trs) {
      continue;
    }
    for (const group of word.trs) {
      const pos = typeof group.pos === 'string' ? group.pos.trim() : '';
      if (!group.tr) {
        continue;
      }
      for (const tr of group.tr) {
        const line = tr && tr.l ? singleLine(textOf(tr.l.i)) : '';
        if (line.length === 0) {
          continue;
        }
        lines.push(pos.length > 0 ? `${pos} ${line}` : line);
      }
    }
  }
  return lines.join('; ');
}

function exampleOf(root) {
  const part = root && root.blng_sents_part ? root.blng_sents_part : undefined;
  const pairs = part && part['sentence-pair'] ? part['sentence-pair'] : [];
  if (Array.isArray(pairs) && pairs.length > 0) {
    const sentence = textOf(pairs[0].sentence).replace(/<\/?b>/g, '');
    if (sentence.length > 0) {
      return singleLine(sentence);
    }
  }
  return '';
}

function posOf(cnLines) {
  if (cnLines.length === 0) {
    return '';
  }
  const match = cnLines[0].match(/^([a-z]{1,6}\.)\s*/);
  return match ? match[1] : '';
}

// ── HTTP：超时 + 重试退避；连续失败过多视为被限流 ─────────────────
let consecutiveFailures = 0;

async function request(url, asBytes) {
  let lastError = '';
  for (let attempt = 0; attempt <= retries; attempt++) {
    try {
      const response = await fetch(url, {
        headers: { 'User-Agent': USER_AGENT },
        signal: AbortSignal.timeout(TIMEOUT_MS)
      });
      if (response.status !== 200) {
        lastError = `http ${response.status}`;
        if (response.status !== 403 && response.status !== 429 && response.status < 500) {
          throw new Error(lastError);
        }
      } else {
        consecutiveFailures = 0;
        return asBytes ? Buffer.from(await response.arrayBuffer()) : await response.text();
      }
    } catch (error) {
      lastError = error && error.name === 'TimeoutError' ? 'timeout' : String(error && error.message ? error.message : error);
    }
    if (attempt < retries) {
      await sleep(1000 * Math.pow(2, attempt));
    }
  }
  consecutiveFailures += 1;
  throw new Error(lastError.length > 0 ? lastError : 'request failed');
}

// ── 候选文件与报告 ───────────────────────────────────────────────
const previous = readJson(OUT_PATH, { meta: {}, words: {} });
const previousWords = previous && previous.words ? previous.words : {};
const updates = {};
for (const key of Object.keys(previousWords)) {
  if (previousWords[key] && previousWords[key].status === 'updated') {
    updates[key] = previousWords[key];
  }
}

function readReport() {
  const rows = new Map();
  if (!fs.existsSync(REPORT_PATH)) {
    return rows;
  }
  const lines = fs.readFileSync(REPORT_PATH, 'utf8').split(/\r?\n/);
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i];
    if (line.trim().length === 0) {
      continue;
    }
    const cells = splitCsv(line);
    if (cells.length < 7) {
      continue;
    }
    const row = {
      word: cells[0], level: cells[1], status: cells[2], field: cells[3],
      fieldsChanged: cells[4], httpStatus: cells[5], reason: cells[6], at: cells[7] || ''
    };
    rows.set(`${row.word.toLowerCase()}|${row.field}`, row);
  }
  return rows;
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

const report = readReport();
const startedAt = new Date().toISOString();

function reportRow(word, level, status, field, fieldsChanged, httpStatus, reason) {
  report.set(`${word.toLowerCase()}|${field}`, {
    word: word, level: level, status: status, field: field,
    fieldsChanged: fieldsChanged, httpStatus: httpStatus, reason: reason, at: new Date().toISOString()
  });
}

function flush(meta) {
  writeJson(OUT_PATH, {
    meta: meta,
    words: updates
  });
  const rows = [...report.values()];
  rows.sort((a, b) => a.word.localeCompare(b.word) || a.field.localeCompare(b.field));
  const lines = ['word,level,status,field,fieldsChanged,httpStatus,reason,at'];
  for (const row of rows) {
    lines.push([row.word, row.level, row.status, row.field, row.fieldsChanged,
      row.httpStatus, row.reason, row.at].map(csvCell).join(','));
  }
  fs.writeFileSync(REPORT_PATH, `${lines.join('\n')}\n`, 'utf8');
}

// ── 音频：有文本结果才下，文件名 uk_/us_ + 规范化单词 ────────────
fs.mkdirSync(AUDIO_DIR, { recursive: true });

function audioKey(word) {
  return word.trim().toLowerCase()
    .replace(/['’]/g, '')
    .replace(/[\s-]+/g, '_')
    .replace(/[^a-z0-9_]/g, '')
    .replace(/_+/g, '_')
    .replace(/^_+|_+$/g, '');
}

function existingAudio(accent, key) {
  for (const ext of ['mp3', 'wav']) {
    const file = `${accent}_${key}.${ext}`;
    const full = path.join(AUDIO_DIR, file);
    if (fs.existsSync(full) && fs.statSync(full).size > MIN_AUDIO_BYTES) {
      return file;
    }
  }
  return '';
}

async function fetchAudio(word, accent) {
  const key = audioKey(word);
  if (key.length === 0) {
    throw new Error('empty audio key');
  }
  const cached = existingAudio(accent, key);
  if (cached.length > 0 && !force) {
    return { file: cached, downloaded: false };
  }
  const type = accent === 'us' ? '2' : '1';
  const data = await request(`${VOICE_URL}?type=${type}&audio=${encodeURIComponent(word)}`, true);
  if (data.length < MIN_AUDIO_BYTES) {
    throw new Error(`short payload ${data.length} bytes`);
  }
  let ext = '';
  if (data.subarray(0, 4).toString('latin1') === 'RIFF') {
    ext = 'wav';
  } else if (data.subarray(0, 3).toString('latin1') === 'ID3' || data[0] === 0xff) {
    ext = 'mp3';
  } else {
    throw new Error('unknown audio container');
  }
  const file = `${accent}_${key}.${ext}`;
  fs.writeFileSync(path.join(AUDIO_DIR, file), data);
  return { file: file, downloaded: true };
}

const previousIndex = readJson(AUDIO_INDEX_PATH, []);
const audioIndex = new Map();
if (Array.isArray(previousIndex)) {
  for (const row of previousIndex) {
    if (row && typeof row.w === 'string') {
      audioIndex.set(row.w.toLowerCase(), row);
    }
  }
}

function flushAudioIndex() {
  const rows = [...audioIndex.values()];
  rows.sort((a, b) => a.w.localeCompare(b.w));
  writeJson(AUDIO_INDEX_PATH, rows);
}

// 文本抓取成功才下来：两个音各下一份，已存在且够大的直接复用。
// 只有真的发了请求才 sleep：否则补跑时 7000 多个词都白等 500ms，一次要跑一个多小时
async function downloadAudioPair(word, level, prefix) {
  const row = audioIndex.get(word.toLowerCase()) || { w: word, uk: '', us: '' };
  for (const accent of ['uk', 'us']) {
    try {
      const result = await fetchAudio(word, accent);
      row[accent] = result.file;
      audioDone += 1;
      // 补跑成功就把之前那条 audio-failed 记录撤掉：报告反映的是当前状态，不是历史流水
      report.delete(`${word.toLowerCase()}|${accent}`);
      if (result.downloaded) {
        await sleep(audioDelay);
      }
    } catch (error) {
      audioFailed += 1;
      reportRow(word, level, 'audio-failed', accent, '', '',
        String(error && error.message ? error.message : error));
      console.log(`${prefix} 音频 ${accent} 失败：${error.message}`);
      await sleep(audioDelay);
    }
  }
  audioIndex.set(word.toLowerCase(), row);
}

// ── 主流程 ───────────────────────────────────────────────────────
const dictionary = readJson(DICT_PATH, null);
if (!Array.isArray(dictionary)) {
  console.error(`FAILED: 读不到词典 ${DICT_PATH}`);
  process.exit(1);
}
const scope = dictionary.filter((entry) => entry && Array.isArray(entry.tags) &&
  entry.tags.some((tag) => SCOPE_TAGS.includes(tag)));
const todo = limit > 0 ? scope.slice(0, limit) : scope;

console.log(`范围 ${scope.length} 条考纲词，本次处理 ${todo.length} 条${withAudio ? '（含音频）' : '（跳过音频）'}`);

let updated = 0;
let unchanged = 0;
let failed = 0;
let audioDone = 0;
let audioFailed = 0;

for (let i = 0; i < todo.length; i++) {
  const entry = todo[i];
  const word = String(entry.word);
  const level = entry.level ? String(entry.level) : '';
  const key = word.toLowerCase();
  const prefix = `[${i + 1}/${todo.length}] ${word}`;

  const cached = updates[key];
  if (cached && cached.status === 'updated' && !force) {
    console.log(`${prefix} 已有候选更新，跳过文本`);
    if (withAudio) {
      await downloadAudioPair(word, level, prefix);
    }
    continue;
  }

  let root = null;
  try {
    const body = await request(`${API_URL}${encodeURIComponent(word)}`, false);
    root = JSON.parse(body);
  } catch (error) {
    failed += 1;
    reportRow(word, level, 'failed', 'text', '', '', String(error && error.message ? error.message : error));
    console.log(`${prefix} 失败：${error.message}`);
    if (consecutiveFailures >= 5) {
      flush({ source: API_URL, fetchedAt: startedAt, scope: scope.length, processed: i + 1,
        updated: updated, unchanged: unchanged, failed: failed });
      console.error('FAILED: 连续请求失败，已停止并落盘');
      process.exit(2);
    }
    await sleep(delay);
    continue;
  }

  const ecWord = ecWordOf(root);
  const cnLines = cnLinesOf(ecWord);
  if (!ecWord || cnLines.length === 0) {
    failed += 1;
    reportRow(word, level, 'failed', 'text', '', '', 'no ec content');
    console.log(`${prefix} 失败：响应里没有词条内容`);
    await sleep(delay);
    continue;
  }

  const next = {
    ipa: phoneOf(ecWord.ukphone, entry.ipa || ''),
    ipaUs: phoneOf(ecWord.usphone, entry.ipaUs || ''),
    phoneticRaw: (ecWord.ukphone || ecWord.usphone || entry.phoneticRaw || '').trim(),
    pos: posOf(cnLines) || (entry.pos || ''),
    meaningCn: cnLines.join('; '),
    meaning: enMeaningOf(root) || (entry.meaning || ''),
    example: exampleOf(root) || (entry.example || '')
  };

  const changed = TARGET_FIELDS.filter((field) => next[field] !== (entry[field] || ''));
  if (changed.length === 0) {
    unchanged += 1;
    delete updates[key];
    reportRow(word, level, 'unchanged', 'text', '', '', '');
    console.log(`${prefix} 无变化`);
  } else {
    updated += 1;
    updates[key] = {
      word: word,
      level: level,
      ipa: next.ipa,
      ipaUs: next.ipaUs,
      phoneticRaw: next.phoneticRaw,
      pos: next.pos,
      meaning: next.meaning,
      meaningCn: next.meaningCn,
      example: next.example,
      status: 'updated',
      fetchedAt: new Date().toISOString()
    };
    reportRow(word, level, 'updated', 'text', changed.join('|'), '200', '');
    console.log(`${prefix} 更新 ${changed.join('|')}`);
  }

  if (withAudio) {
    await downloadAudioPair(word, level, prefix);
  }

  if ((i + 1) % SAVE_EVERY === 0) {
    flush({ source: API_URL, fetchedAt: startedAt, scope: scope.length, processed: i + 1,
      updated: updated, unchanged: unchanged, failed: failed });
    flushAudioIndex();
  }
  await sleep(delay);
}

flush({ source: API_URL, fetchedAt: startedAt, scope: scope.length, processed: todo.length,
  updated: updated, unchanged: unchanged, failed: failed });
flushAudioIndex();

console.log(`完成：更新 ${updated}，无变化 ${unchanged}，失败 ${failed}；` +
  `音频新增/命中 ${audioDone}，音频失败 ${audioFailed}`);
console.log(`候选：${OUT_PATH}`);
console.log(`报告：${REPORT_PATH}`);
console.log(`音频：${AUDIO_DIR}（清单 ${AUDIO_INDEX_PATH}）`);
