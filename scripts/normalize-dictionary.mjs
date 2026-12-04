import fs from 'node:fs';

// 内置词典清洗脚本：随包 pep_dictionary.json 是唯一权威（数据库不再存内置词条），
// 所以这里改一次，所有新旧安装下次启动都会生效。
// 用法：node scripts/normalize-dictionary.mjs [--dry]
//
// 规则（只动「明显是脏数据」的格子）：
//   1. 释义里的 \n / \r 折成单行分隔符：练习选项行是定高的
//   2. 音标里被破坏成反斜杠的 ɜ（conversely、urbanist 那批）还原成 ɜː
//   3. 音标字段去不可见字符；含汉字/全角标点的整格清空
//   4. ipaUs 是拼写本身（/grandpa/）或纯 ASCII（变音符号被剥掉）时清空，
//      交给运行时的 ipaFor 回退到英式音标
// 收尾自检：任何字段还剩反斜杠就中止并报错，不把没见过的转义悄悄吞掉。

const FILE = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const FIELDS = ['word', 'ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example'];
// 释义内的多义项分隔符：练习选项行是定高的单行，不能变成真换行
const SENSE_SEPARATOR = '; ';
const dry = process.argv.includes('--dry');

// 零宽空格会把 ɝ 这类符号切断，音标逐符号匹配直接失效（absurd / current 那批全中）
const INVISIBLE = /[\u200B-\u200D\uFEFF\u00AD\u2060]/g;
// 同一个字符集的无状态版本：带 g 的正则 .test() 会推进 lastIndex，连续检查会漏报
const INVISIBLE_TEST = /[\u200B-\u200D\uFEFF\u00AD\u2060]/;
// 音标格里出现汉字或全角标点，说明这一格串了行，不是音标
const NOT_IPA = /[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]/;
// 反斜杠越界：源数据把 ɜ 写成一到四个反斜杠，中间还可能插空格（/ˈ\\\\ ː bənist/）
const BROKEN_SCHWA = /\\+\s*(?=ː)/g;
const BROKEN_LEAD = /\\+(?=ɜ)/g;

const list = JSON.parse(fs.readFileSync(FILE, 'utf8'));
const total = list.length;

function cleanSenses(value) {
  return value
    .split(/(?:\\n|\\r)+/)
    .map((part) => part.trim())
    .filter((part) => part.length > 0)
    .join(SENSE_SEPARATOR);
}

// 比较音标与拼写时先抹掉这些：斜杠、重音、空格、连字符、撇号
function bare(ipa) {
  return ipa.replace(/[/[\]\sˈˌ.'’,:ː-]/g, '').toLowerCase();
}

// 这一格其实是拼写：抹掉符号后与单词完全一致（grandpa → /grandpa/）
function looksLikeSpelling(ipa, word) {
  const key = bare(ipa);
  return key.length > 0 && key === bare(word);
}

// 纯 ASCII 说明变音符号被整批剥掉了（aid → /ed/、crayon → /krern/），不是美式音标
function isAsciiOnly(ipa) {
  return !/[^\x20-\x7E]/.test(ipa);
}

let changedMeaning = 0;
let changedIpa = 0;
let invisibleFixed = 0;
let ipaCleared = 0;
let usCleared = 0;
let usEmpty = 0;

for (const entry of list) {
  for (const field of ['meaning', 'meaningCn']) {
    const value = entry[field];
    if (typeof value !== 'string' || (!value.includes('\\n') && !value.includes('\\r'))) continue;
    const fixed = cleanSenses(value);
    if (fixed !== value) {
      entry[field] = fixed;
      changedMeaning += 1;
    }
  }
  for (const field of ['ipa', 'ipaUs']) {
    const value = entry[field];
    if (typeof value !== 'string' || !value.includes('\\')) continue;
    const fixed = value.replace(BROKEN_SCHWA, 'ɜː').replace(BROKEN_LEAD, '')
      .replace(/ː{2,}/g, 'ː')
      .replace(/(ː) +/g, '$1');
    if (fixed !== value) {
      entry[field] = fixed;
      changedIpa += 1;
    }
  }
  for (const field of FIELDS) {
    const value = entry[field];
    if (typeof value !== 'string' || value.length === 0) continue;
    const stripped = value.replace(INVISIBLE, '');
    if (stripped !== value) {
      entry[field] = stripped;
      invisibleFixed += 1;
    }
  }
  for (const field of ['ipa', 'ipaUs']) {
    const value = entry[field];
    if (typeof value !== 'string' || value.length === 0) continue;
    if (NOT_IPA.test(value)) {
      entry[field] = '';
      ipaCleared += 1;
    }
  }
  const us = entry.ipaUs;
  if (typeof us === 'string' && us.length > 0 && (looksLikeSpelling(us, entry.word) || isAsciiOnly(us))) {
    entry.ipaUs = '';
    usCleared += 1;
  }
  if (typeof entry.ipaUs === 'string' && entry.ipaUs.length === 0) {
    usEmpty += 1;
  }
}

// 收尾自检：清洗后还留着反斜杠说明碰到了不认识的转义形态
const leftovers = [];
for (const entry of list) {
  for (const field of FIELDS) {
    const value = entry[field];
    if (typeof value === 'string' && value.includes('\\')) {
      const shape = `${entry.word}|${field}|${value.slice(0, 40)}`;
      if (leftovers.length < 5) leftovers.push(shape);
      continue;
    }
  }
}
if (leftovers.length > 0) {
  console.error(`unrepaired escapes: ${leftovers.join(' ; ')}`);
  process.exit(1);
}

const report = `total=${total} meaningFields=${changedMeaning} ipaFields=${changedIpa} ` +
  `invisibleFixed=${invisibleFixed} ipaCleared=${ipaCleared} usCleared=${usCleared} usEmpty=${usEmpty}`;
if (dry) {
  console.log(`dry ${report}`);
  process.exit(0);
}
if (changedMeaning + changedIpa + invisibleFixed + ipaCleared + usCleared === 0) {
  console.log(`nothing to do ${report}`);
  process.exit(0);
}

// 与原文件保持同一份序列化格式，diff 只落在被改的行上
const text = JSON.stringify(list, null, 1).replace(/\n/g, '\r\n');
fs.writeFileSync(FILE, text, 'utf8');
console.log(`rewritten ${report}`);

const after = JSON.parse(fs.readFileSync(FILE, 'utf8'));
let leftBackslash = 0;
let leftInvisible = 0;
let leftSpellingUs = 0;
let leftAsciiUs = 0;
for (const entry of after) {
  for (const field of FIELDS) {
    const value = entry[field];
    if (typeof value !== 'string') continue;
    if (value.includes('\\')) leftBackslash += 1;
    if (INVISIBLE_TEST.test(value)) leftInvisible += 1;
  }
  const us = entry.ipaUs;
  if (typeof us === 'string' && us.length > 0) {
    if (looksLikeSpelling(us, entry.word)) leftSpellingUs += 1;
    else if (isAsciiOnly(us)) leftAsciiUs += 1;
  }
}
console.log(`verify total=${after.length} remainingBackslashes=${leftBackslash} ` +
  `remainingInvisible=${leftInvisible} remainingSpellingUs=${leftSpellingUs} remainingAsciiUs=${leftAsciiUs}`);
