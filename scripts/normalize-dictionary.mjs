import fs from 'node:fs';

// 内置词典清洗脚本：随包 pep_dictionary.json 是唯一权威（数据库不再存内置词条），
// 所以这里改一次，所有新旧安装下次启动都会生效。
// 用法：node scripts/normalize-dictionary.mjs [--dry]

const FILE = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const FIELDS = ['word', 'ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example'];
// 释义内的多义项分隔符：练习选项行是定高的单行，不能变成真换行
const SENSE_SEPARATOR = '; ';
const dry = process.argv.includes('--dry');

const list = JSON.parse(fs.readFileSync(FILE, 'utf8'));
const total = list.length;

// 未知反斜杠形态一律中止，避免以后的数据悄悄带进脏字符
function auditEscapes() {
  const shapes = [];
  for (const entry of list) {
    for (const field of FIELDS) {
      const value = entry[field];
      if (typeof value !== 'string' || !value.includes('\\')) continue;
      for (const run of value.match(/\\+/g) || []) {
        const index = value.indexOf(run);
        const next = value.charAt(index + run.length);
        const shape = `${field}|len=${run.length}|next=${next}`;
        if (!shapes.includes(shape)) shapes.push(shape);
      }
    }
  }
  return shapes;
}

const allowed = ['meaning|len=1|next=n', 'meaningCn|len=1|next=n', 'ipa|len=2|next=ː', 'ipa|len=4|next=ː',
  'ipa|len=2|next=ɜ'];
const found = auditEscapes();
const unexpected = found.filter((shape) => !allowed.includes(shape));
if (unexpected.length > 0) {
  console.error(`unexpected escapes: ${unexpected.join(', ')}`);
  process.exit(1);
}

function cleanSenses(value) {
  return value
    .split('\\n')
    .map((part) => part.trim())
    .filter((part) => part.length > 0)
    .join(SENSE_SEPARATOR);
}

let changedMeaning = 0;
let changedIpa = 0;
for (const entry of list) {
  for (const field of ['meaning', 'meaningCn']) {
    const value = entry[field];
    if (typeof value !== 'string' || !value.includes('\\n')) continue;
    entry[field] = cleanSenses(value);
    changedMeaning += 1;
  }
  for (const field of ['ipa', 'ipaUs']) {
    const value = entry[field];
    if (typeof value !== 'string' || !value.includes('\\')) continue;
    // 源数据把 bird 元音 ɜ 破坏成反斜杠（conversely / permanently / universally）
    const fixed = value.replace(/\\+ː/g, 'ɜː').replace(/\\+(?=ɜ)/g, '');
    if (fixed !== value) {
      entry[field] = fixed;
      changedIpa += 1;
    }
  }
}

const report = `total=${total} meaningFields=${changedMeaning} ipaFields=${changedIpa}`;
if (dry) {
  console.log(`dry ${report}`);
  process.exit(0);
}
if (changedMeaning + changedIpa === 0) {
  console.log(`nothing to do ${report}`);
  process.exit(0);
}

// 与原文件保持同一份序列化格式，diff 只落在被改的行上
const text = JSON.stringify(list, null, 1).replace(/\n/g, '\r\n');
fs.writeFileSync(FILE, text, 'utf8');
console.log(`rewritten ${report}`);

const after = JSON.parse(fs.readFileSync(FILE, 'utf8'));
let left = 0;
for (const entry of after) {
  for (const field of FIELDS) {
    const value = entry[field];
    if (typeof value === 'string' && value.includes('\\')) left += 1;
  }
}
console.log(`verify total=${after.length} remainingBackslashes=${left}`);
