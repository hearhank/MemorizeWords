// 把「只有中文释义、没有英文释义」的词条补上英文：用 MyMemory 免费翻译接口，
// 结果缓存到 dictionary_cleanup/zh_en_cache.json，由 build-graded-dictionary.mjs 离线读取。
// 构建时不联网；缓存可随仓库提交，脚本支持中断续跑（每 10 条落盘一次）。
//
// 用法：node scripts/fetch-english-meanings.mjs [--limit N] [--delay 1100]
//   --limit N   本次最多请求多少条（续跑用）
//   --delay ms  两次请求的间隔，默认 1100ms

import fs from 'node:fs';
import path from 'node:path';

const DICT_PATH = 'Words/src/main/resources/rawfile/pep_dictionary.json';
const CACHE_PATH = 'dictionary_cleanup/zh_en_cache.json';
const ENDPOINT = 'https://api.mymemory.translated.net/get';

const args = process.argv.slice(2);
function argValue(name, fallback) {
  const index = args.indexOf(name);
  if (index < 0 || index + 1 >= args.length) return fallback;
  const value = Number(args[index + 1]);
  return Number.isFinite(value) ? value : fallback;
}
const limit = argValue('--limit', Number.MAX_SAFE_INTEGER);
const delayMs = argValue('--delay', 1100);

function fail(message) {
  console.error('FAILED: ' + message);
  process.exit(1);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// 中文释义里的词性前缀与领域标记（[网络]/[医]/<法>）不参与翻译，
// 剩下的分句用 ; 连起来，翻译结果才像英文释义而不是一串标签
function glossOf(meaningCn) {
  let text = meaningCn
    .replace(/\\r\\n|\\n|\\r/g, '; ')
    .replace(/\[[^\]]*\]/g, ' ')
    .replace(/<[^>]*>/g, ' ')
    .replace(/^\s*(abbr|adj|adv|aux|art|conj|int|num|prep|pron|pref|suf|vi|vt|ad|a|n|v)\.\s*/i, '')
    .replace(/[；;]+/g, '; ')
    .replace(/[，,、]+/g, ', ')
    .replace(/\s+/g, ' ')
    .trim();
  if (text.length > 160) {
    text = text.slice(0, 160);
  }
  return text;
}

// 翻译回来的文本会有空白、全大写的短词；统一成卡片能显示的形态
function normalizeEnglish(raw) {
  let text = String(raw)
    .replace(/\s+/g, ' ')
    .replace(/^['"“”]+|['"“”]+$/g, '')
    .trim();
  if (text.length === 0) return '';
  if (text === text.toUpperCase() && text.length > 1) {
    text = text.charAt(0).toUpperCase() + text.slice(1).toLowerCase();
  }
  return text;
}

async function translate(gloss) {
  const url = `${ENDPOINT}?q=${encodeURIComponent(gloss)}&langpair=${encodeURIComponent('zh-CN|en')}`;
  const response = await fetch(url, { signal: AbortSignal.timeout(15000) });
  if (!response.ok) {
    return { en: '', error: `http ${response.status}` };
  }
  const body = await response.json();
  if (body.responseStatus !== 200) {
    return { en: '', error: `status ${body.responseStatus} ${body.responseDetails || ''}`.trim() };
  }
  const en = normalizeEnglish(body.responseData && body.responseData.translatedText);
  return { en: en, error: en.length === 0 ? 'empty' : '' };
}

if (!fs.existsSync(DICT_PATH)) fail(`dictionary not found: ${DICT_PATH}`);
const dict = JSON.parse(fs.readFileSync(DICT_PATH, 'utf8'));

const cache = fs.existsSync(CACHE_PATH) ? JSON.parse(fs.readFileSync(CACHE_PATH, 'utf8')) : {};
const pending = dict.filter((entry) => entry.meaning.length === 0 && entry.meaningCn.length > 0);
const todo = pending.filter((entry) => {
  const cached = cache[entry.word];
  return cached === undefined || !cached.en;
});
console.log(`需要英文释义 ${pending.length} 条，其中未缓存 ${todo.length} 条`);

let done = 0;
let ok = 0;
let failed = 0;
let saved = 0;

function save() {
  const sorted = {};
  for (const key of Object.keys(cache).sort()) sorted[key] = cache[key];
  fs.writeFileSync(CACHE_PATH, JSON.stringify(sorted, null, 1) + '\n', 'utf8');
}

for (const entry of todo) {
  if (done >= limit) break;
  const gloss = glossOf(entry.meaningCn);
  if (gloss.length === 0) {
    cache[entry.word] = { en: '', at: 0, error: 'empty-gloss' };
    continue;
  }
  let result = { en: '', error: '' };
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      result = await translate(gloss);
    } catch (error) {
      result = { en: '', error: `${error}` };
    }
    if (result.en.length > 0) break;
    if (/quota|429/i.test(result.error)) {
      console.log(`配额限制：${result.error}，先停下来`);
      save();
      process.exit(0);
    }
    await sleep(3000);
  }
  cache[entry.word] = { en: result.en, at: Date.now(), error: result.error };
  done += 1;
  if (result.en.length > 0) ok += 1; else failed += 1;
  if (done % 10 === 0) {
    save();
    saved = done;
    console.log(`进度 ${done}/${Math.min(todo.length, limit)}  成功 ${ok}  失败 ${failed}`);
  }
  await sleep(delayMs);
}

save();
console.log(`完成：请求 ${done} 条，成功 ${ok}，失败 ${failed}，缓存共 ${Object.keys(cache).length} 条`);
