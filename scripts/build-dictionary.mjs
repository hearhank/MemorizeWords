// 生成 pep_dictionary.json：
//   1. 修现有音标里混入另一套符号的条目
//   2. 用 cmudict 补缺失的美式音标
//   3. 合并 ECDICT 的高频词（现有词条优先）
//
// 用法：
//   node scripts/build-dictionary.mjs <ecdict.csv> [--top N] [--replace] [--keep-phrases]
//   --top N        只取词频前 N 的 ECDICT 词（0 或不传表示全量）
//   --replace      不保留现有词库，只用 ECDICT（课程词库会大量缺失）
//   --keep-phrases 保留含空格的短语词条（默认过滤）
import fs from 'node:fs';
import path from 'node:path';

const DICT_PATH = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const CMU_PATH = 'dictionary_cleanup/cmudict.dict';

// ── CSV ──────────────────────────────────────────────────────────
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
      rows.push(row);
      row = [];
      field = '';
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

// ECDICT 的音标用老式字符：西里尔 ә、直引号重音、冒号长音、ai/ei 合并写法
function normPhonetic(raw) {
  return raw
    .replace(/ә/g, 'ə')
    .replace(/'/g, 'ˈ')
    .replace(/,/g, 'ˌ')
    .replace(/:/g, 'ː')
    .replace(/ai/g, 'aɪ')
    .replace(/ei/g, 'eɪ')
    .replace(/ɔi/g, 'ɔɪ')
    .replace(/au/g, 'aʊ')
    .replace(/tʃ/g, 'tʃ')
    .replace(/\s+/g, ' ')
    .trim();
}

function cleanTranslation(raw) {
  return raw
    .replace(/\\n/g, '; ')
    .replace(/\[网络\]/g, ' ')
    .replace(/\s+/g, ' ')
    .replace(/^[;\s]+|[;\s]+$/g, '')
    .trim();
}

function posOf(translation) {
  const m = /^\s*(n|vt|vi|v|adj|adv|prep|conj|pron|num|art|int)\./i.exec(translation);
  return m ? `${m[1].toLowerCase()}.` : '';
}

// ── ARPAbet → IPA ────────────────────────────────────────────────
const ARPABET = {
  AA: 'ɑː', AE: 'æ', AH: 'ʌ', AO: 'ɔː', AW: 'aʊ', AY: 'aɪ',
  B: 'b', CH: 'tʃ', D: 'd', DH: 'ð', EH: 'e', ER: 'ɝ', EY: 'eɪ',
  F: 'f', G: 'ɡ', HH: 'h', IH: 'ɪ', IY: 'iː', JH: 'dʒ', K: 'k',
  L: 'l', M: 'm', N: 'n', NG: 'ŋ', OW: 'oʊ', OY: 'ɔɪ', P: 'p',
  R: 'r', S: 's', SH: 'ʃ', T: 't', TH: 'θ', UH: 'ʊ', UW: 'uː',
  V: 'v', W: 'w', Y: 'j', Z: 'z', ZH: 'ʒ'
};
const VOWELS = 'ɑæʌɔaeɛiɪuʊəɝɚo';
const isVowel = (s) => VOWELS.includes(s[0]);

function arpabetToIpa(tokens) {
  const items = [];
  for (const tok of tokens) {
    const m = /^([A-Z]+)([0-2])?$/.exec(tok);
    if (!m) continue;
    const base = m[1];
    const stress = m[2];
    let sym = ARPABET[base];
    if (sym === undefined) continue;
    if (base === 'AH' && stress === '0') sym = 'ə';
    if (base === 'ER' && stress === '0') sym = 'ɚ';
    items.push({ sym, st: stress === '1' ? 1 : stress === '2' ? 2 : 0 });
  }
  const parts = items.map((it) => it.sym);
  for (let i = 0; i < items.length; i++) {
    if (items[i].st === 0) continue;
    let j = i;
    if (j > 0 && !isVowel(items[j - 1].sym)) j -= 1;
    parts[j] = (items[i].st === 1 ? 'ˈ' : 'ˌ') + parts[j];
  }
  return parts.join('');
}

function loadCmudict(file) {
  const map = new Map();
  if (!fs.existsSync(file)) return map;
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    if (!line || line.startsWith(';;;')) continue;
    const sp = line.trim().split(/\s+/);
    if (sp.length < 2) continue;
    const w = sp[0];
    if (/\(\d+\)$/.test(w)) continue;
    const key = w.toLowerCase();
    if (!map.has(key)) map.set(key, sp.slice(1));
  }
  return map;
}

// ── 音素级判定 ──────────────────────────────────────────────────
// 符号表用于把音标字符串切成音素：字符串包含判断会把 aɪə 里的 ɪə 误认成双元音，
// 必须按最长匹配切分后才能确认是否真的存在某个音素。
const IPA_SYMBOLS = [
  'iː', 'ɒ', 'əʊ', 'ɪə', 'eə', 'ʊə', 'ɑː', 'ɔː', 'uː', 'ɜː', 'eɪ', 'aɪ', 'ɔɪ', 'aʊ',
  'oʊ', 'ɝ', 'ɚ', 'ɑ', 'ɔ', 'ɛ', 'ɜ',
  'ɪ', 'e', 'æ', 'ʌ', 'ʊ', 'ə',
  'tʃ', 'dʒ', 'tr', 'dr', 'ts', 'dz',
  'p', 'b', 't', 'd', 'k', 'ɡ', 'g', 'f', 'v', 'θ', 'ð', 's', 'z', 'ʃ', 'ʒ', 'h',
  'm', 'n', 'ŋ', 'l', 'r', 'j', 'w'
].sort((a, b) => b.length - a.length);

function tokenizeIpa(raw) {
  const s = cleanIpa(raw);
  const out = [];
  let i = 0;
  while (i < s.length) {
    const c = s[i];
    if (c === 'ˈ' || c === 'ˌ' || c === ' ') {
      out.push(c);
      i += 1;
      continue;
    }
    let matched = '';
    for (const sym of IPA_SYMBOLS) {
      if (s.startsWith(sym, i)) {
        matched = sym;
        break;
      }
    }
    if (matched.length > 0) {
      out.push(matched);
      i += matched.length;
    } else {
      out.push(c);
      i += 1;
    }
  }
  return out;
}

const US_MAP = { 'əʊ': 'oʊ', 'ɪə': 'ɪr', 'eə': 'er', 'ʊə': 'ʊr', 'ɜː': 'ɝ' };
const BR_MAP = { 'oʊ': 'əʊ', 'ɚ': 'ə' };

function convertTokens(tokens, map) {
  let out = '';
  for (const t of tokens) {
    out += Object.prototype.hasOwnProperty.call(map, t) ? map[t] : t;
  }
  return out;
}

const cleanIpa = (s) => (s || '').replace(/^\/|\/$/g, '').trim();
const wrapIpa = (s) => `/${s}/`;
const MANUAL_US = {
  'do a good job': '/du ə ɡʊd dʒɑːb/',
  'good job': '/ɡʊd dʒɑːb/',
  'job': '/dʒɑːb/',
  'Los Angeles': '/lɔːs ˈændʒəˌliːz/',
  'what': '/hwʌt/',
  'What about...?': '/hwʌt əˈbaʊt/'
};

function fixExisting(list) {
  let us = 0;
  let br = 0;
  let shortU = 0;
  for (const e of list) {
    if (MANUAL_US[e.word] !== undefined) {
      e.ipaUs = MANUAL_US[e.word];
      us += 1;
      continue;
    }
    if (fixShortU(e)) {
      shortU += 1;
    }
    const u = cleanIpa(e.ipaUs);
    if (u) {
      const tokens = tokenizeIpa(u);
      if (tokens.some((t) => Object.prototype.hasOwnProperty.call(US_MAP, t))) {
        e.ipaUs = wrapIpa(convertTokens(tokens, US_MAP));
        us += 1;
      }
    }
    const b = cleanIpa(e.ipa);
    if (b) {
      const tokens = tokenizeIpa(b);
      if (tokens.some((t) => Object.prototype.hasOwnProperty.call(BR_MAP, t))) {
        e.ipa = wrapIpa(convertTokens(tokens, BR_MAP));
        br += 1;
      }
    }
  }
  return { us, br, shortU };
}

// 美式字段把 uː 简写成 ʊ（cute /kjʊt/、approve /əˈprʊv/）：
// 英式明确标了长音 uː、并且整条英式音标里没有任何 ʊ 时，
// 美式那个 ʊ 只能是长音丢了记号，改回 uː
function fixShortU(e) {
  const uk = cleanIpa(e.ipa);
  const us = cleanIpa(e.ipaUs);
  if (!uk || !us) return false;
  if (!uk.includes('uː') && !uk.includes('u:')) return false;
  if (uk.includes('ʊ')) return false;
  const usTokens = tokenizeIpa(us);
  if (usTokens.includes('ʊ') && !usTokens.includes('uː')) {
    e.ipaUs = wrapIpa(us.split('ʊ').join('uː'));
    return true;
  }
  return false;
}

function fillMissingUs(list, cmu) {
  let filled = 0;
  for (const e of list) {
    if (cleanIpa(e.ipaUs)) continue;
    if (!/^[A-Za-z][A-Za-z\-']*$/.test(e.word)) continue;
    const tokens = cmu.get(e.word.toLowerCase());
    if (!tokens) continue;
    const ipa = arpabetToIpa(tokens);
    if (!ipa) continue;
    e.ipaUs = wrapIpa(ipa);
    filled += 1;
  }
  return filled;
}

// ── 主流程 ──────────────────────────────────────────────────────
const args = process.argv.slice(2);
const csvPath = args.find((a) => !a.startsWith('--'));
const replace = args.includes('--replace');
const keepPhrases = args.includes('--keep-phrases');
const topIndex = args.indexOf('--top');
const top = topIndex >= 0 ? parseInt(args[topIndex + 1] || '0', 10) || 0 : 0;

if (!csvPath) {
  console.error('usage: node scripts/build-dictionary.mjs <ecdict.csv> [--top N] [--replace] [--keep-phrases]');
  process.exit(1);
}

const cmu = loadCmudict(CMU_PATH);
const existing = replace ? [] : JSON.parse(fs.readFileSync(DICT_PATH, 'utf8'));

const fixed = replace ? { us: 0, br: 0 } : fixExisting(existing);
const filledUs = replace ? 0 : fillMissingUs(existing, cmu);

const rows = parseCsv(fs.readFileSync(csvPath, 'utf8'));
const header = rows[0].map((h) => h.trim());
const idx = {};
header.forEach((h, i) => { idx[h] = i; });
const need = ['word', 'phonetic', 'definition', 'translation', 'pos', 'tag', 'bnc', 'frq'];
const missing = need.filter((h) => idx[h] === undefined);
if (missing.length > 0) {
  console.error(`CSV 缺少列: ${missing.join(', ')}`);
  process.exit(1);
}

const seen = new Set(existing.map((e) => e.word.toLowerCase()));
const candidates = [];
for (let r = 1; r < rows.length; r++) {
  const row = rows[r];
  if (row.length < header.length) continue;
  const word = (row[idx.word] || '').trim();
  if (word.length === 0) continue;
  if (!keepPhrases && /\s/.test(word)) continue;
  if (seen.has(word.toLowerCase())) continue;
  const translation = cleanTranslation(row[idx.translation] || '');
  const definition = (row[idx.definition] || '').replace(/\\n/g, ' ').trim();
  if (translation.length === 0 && definition.length === 0) continue;
  const frq = parseInt(row[idx.frq] || '0', 10) || 0;
  const bnc = parseInt(row[idx.bnc] || '0', 10) || 0;
  const rank = frq > 0 ? frq : bnc > 0 ? bnc + 1000000 : Number.MAX_SAFE_INTEGER;
  candidates.push({ row, word, translation, definition, rank });
}
candidates.sort((a, b) => a.rank - b.rank);
const picked = top > 0 ? candidates.slice(0, top) : candidates;

const added = [];
for (const c of picked) {
  const phonetic = normPhonetic(c.row[idx.phonetic] || '');
  const usTokens = cmu.get(c.word.toLowerCase());
  const usIpa = usTokens ? arpabetToIpa(usTokens) : '';
  const pos = posOf(c.translation) || (c.row[idx.pos] || '').trim();
  added.push({
    word: c.word,
    ipa: phonetic.length > 0 ? wrapIpa(phonetic) : '',
    ipaUs: usIpa.length > 0 ? wrapIpa(usIpa) : '',
    pos,
    meaning: c.definition,
    meaningCn: c.translation,
    example: '',
    builtin: true
  });
}

const merged = existing.concat(added);
fs.writeFileSync(DICT_PATH, JSON.stringify(merged, null, 1), 'utf8');

const withIpa = merged.filter((e) => cleanIpa(e.ipa).length > 0).length;
const withUs = merged.filter((e) => cleanIpa(e.ipaUs).length > 0).length;
const bytes = fs.statSync(DICT_PATH).size;
console.log(JSON.stringify({
  csv: path.basename(csvPath),
  mode: replace ? 'replace' : 'merge',
  topLimit: top > 0 ? top : 'all',
  phraseFilter: !keepPhrases,
  ecdictCandidates: candidates.length,
  ecdictPicked: picked.length,
  added: added.length,
  fixedIpaUs: fixed.us,
  fixedIpa: fixed.br,
  filledUs,
  total: merged.length,
  withIpa,
  withUs,
  fileMB: +(bytes / 1024 / 1024).toFixed(1)
}, null, 2));
