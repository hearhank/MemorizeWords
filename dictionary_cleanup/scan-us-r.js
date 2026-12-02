// 找出美式音标字段里多出来的 r：词典的 ipaUs 是机器生成的，
// 会把 /ɪə/、/ə/ 写成 /ɪr/、/r/（amphibian /æmˈfɪbɪrn/、serious /ˈsɪrɪrs/）。
// 判定用 cmudict.dict 当美式基准：IPA 侧的卷舌计数（r / ɝ / ɚ）
// 比 CMUdict 的 R + ER 还多，就是凭空多出来的 r。
//
// 用法：node dictionary_cleanup/scan-us-r.js [--write]
// 不带 --write 只打印统计与样例。

const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const dictPath = path.join(root, 'Words/src/main/resources/rawfile/pep_dictionary.json');
const cmuPath = path.join(__dirname, 'cmudict.dict');
const queuePath = path.join(__dirname, 'ipa_manual_queue.csv');

function loadCmu(file) {
  const map = new Map();
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    if (!line || line.startsWith(';;;')) continue;
    const hash = line.indexOf('#');
    const text = hash >= 0 ? line.slice(0, hash) : line;
    const parts = text.trim().split(/\s+/);
    if (parts.length < 2) continue;
    const word = parts[0].toLowerCase().replace(/\(\d+\)$/, '');
    if (!map.has(word)) map.set(word, []);
    map.get(word).push(parts.slice(1));
  }
  return map;
}

function ipaR(ipa) {
  // 括注是说明性文字（(for v.)）或可选音（(r)），不能当音素计数
  const text = ipa.replace(/\([^)]*\)/g, '');
  let n = 0;
  for (const ch of text) {
    if (ch === 'r' || ch === 'ɝ' || ch === 'ɚ') n += 1;
  }
  return n;
}

// 一个字段里可能用逗号拼了几份读音（cigarette /ˌsɪɡəˈret, ˈsɪɡəˌret/），按份取最大
function ipaRReadings(ipa) {
  let max = 0;
  for (const part of ipa.split(',')) {
    const n = ipaR(part);
    if (n > max) max = n;
  }
  return max;
}

function cmuR(phones) {
  let n = 0;
  for (const p of phones) {
    const base = p.replace(/\d/g, '');
    if (base === 'R' || base === 'ER') n += 1;
  }
  return n;
}

function keyOf(word) {
  return word.toLowerCase().replace(/[.,;:!?]+$/, '');
}

const cmu = loadCmu(cmuPath);
const dict = JSON.parse(fs.readFileSync(dictPath, 'utf8'));

const extra = [];
const missingR = [];
let noCmu = 0;
for (const e of dict) {
  const us = (e.ipaUs || '').trim();
  if (us.length === 0) continue;
  const counts = cmu.get(keyOf(e.word));
  if (!counts) {
    noCmu += 1;
    continue;
  }
  const ours = ipaRReadings(us);
  const theirs = Math.max(...counts.map(cmuR));
  if (ours > theirs) {
    extra.push({ word: e.word, field: 'ipaUs', ipa: us, reason: 'us_r', theirs: theirs, ours: ours, uk: e.ipa });
  } else if (ours < theirs) {
    missingR.push(e);
  }
}

console.log(`美式字段多出 r：${extra.length} 条`);
console.log(`美式字段少了 r：${missingR.length} 条（另一类问题，不入队）`);
console.log(`词典无 cmudict 对照：${noCmu} 条`);

const sample = extra.slice(0, 40);
for (const f of sample) {
  console.log(`  ${f.word.padEnd(18)} ${f.ipa.padEnd(18)} r=${f.ours} cmu=${f.theirs}`);
}

if (process.argv.includes('--write')) {
  const existing = new Set();
  for (const line of fs.readFileSync(queuePath, 'utf8').split(/\r?\n/)) {
    if (line.startsWith('"')) existing.add(line.slice(1, line.indexOf('","')));
  }
  const rows = extra
    .filter((f) => !existing.has(f.word))
    .sort((a, b) => (a.word.toLowerCase() < b.word.toLowerCase() ? -1 : a.word.toLowerCase() > b.word.toLowerCase() ? 1 : 0))
    .map((f) => `"${f.word}","${f.field}","${f.ipa}","${f.reason}"`);
  // 队列最后一行可能没有换行符，直接追加会把两行粘在一起
  const tail = fs.readFileSync(queuePath, 'utf8');
  const prefix = tail.length > 0 && !tail.endsWith('\n') ? '\n' : '';
  fs.appendFileSync(queuePath, prefix + rows.join('\n') + '\n', 'utf8');
  console.log(`已追加 ${rows.length} 条到 ipa_manual_queue.csv`);
}
