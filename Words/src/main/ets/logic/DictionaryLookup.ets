export const DEFAULT_LOOKUP_URL = 'https://dict.youdao.com/jsonapi?q={word}';
// 在线查词只接受 https + 白名单域名，避免明文传输和任意地址探测
export const DEFAULT_LOOKUP_HOST = 'dict.youdao.com';
// 剑桥词典：页面是 HTML，音标带 strong / weak 标注
export const CAMBRIDGE_LOOKUP_URL: string =
  'https://dictionary.cambridge.org/zhs/%E8%AF%8D%E5%85%B8/%E8%8B%B1%E8%AF%AD/{word}';
export const CAMBRIDGE_HOST: string = 'dictionary.cambridge.org';
// 响应体上限 512 KB，超过即视为失败
export const LOOKUP_MAX_BYTES: number = 512 * 1024;
// 剑桥页面实测 450 KB ~ 1 MB，HTML 路径单独给更大的上限
export const LOOKUP_MAX_BYTES_HTML: number = 2 * 1024 * 1024;
export const LOOKUP_SOURCE_YOUDAO: string = 'youdao';
export const LOOKUP_SOURCE_CAMBRIDGE: string = 'cambridge';
export const LOOKUP_SOURCE_CUSTOM: string = 'custom';

// 来源取值只认三种，非法或缺失一律按有道处理
export function lookupSourceOf(value: string): string {
  if (value === LOOKUP_SOURCE_CAMBRIDGE) {
    return LOOKUP_SOURCE_CAMBRIDGE;
  }
  if (value === LOOKUP_SOURCE_CUSTOM) {
    return LOOKUP_SOURCE_CUSTOM;
  }
  return LOOKUP_SOURCE_YOUDAO;
}

// 返回 '' 表示可用；scheme 表示非 https；chars 表示含反斜杠/空白/控制字符；host 表示域名不在白名单
export function lookupUrlError(template: string, extraHosts: string): string {
  const base = template.trim().length > 0 ? template.trim() : DEFAULT_LOOKUP_URL;
  const lower = base.toLowerCase();
  if (!lower.startsWith('https://')) {
    return 'scheme';
  }
  const rest = lower.substring('https://'.length);
  let end = rest.length;
  for (let i = 0; i < rest.length; i++) {
    const ch = rest.charAt(i);
    if (ch === '/' || ch === '?' || ch === '#') {
      end = i;
      break;
    }
  }
  let host = rest.substring(0, end);
  // 反斜杠、空白与控制字符在不同实现里可能被当作分隔符，单独提示，避免用户误以为是 https 问题
  for (let i = 0; i < host.length; i++) {
    const code = host.charCodeAt(i);
    if (host.charAt(i) === '\\' || code <= 32 || code === 127) {
      return 'chars';
    }
  }
  const at = host.indexOf('@');
  if (at >= 0) {
    host = host.substring(at + 1);
  }
  const colon = host.indexOf(':');
  if (colon >= 0) {
    host = host.substring(0, colon);
  }
  if (host.length === 0) {
    return 'host';
  }
  if (host === DEFAULT_LOOKUP_HOST || host === CAMBRIDGE_HOST) {
    return '';
  }
  const items: string[] = extraHosts.split(',');
  for (const raw of items) {
    const item = raw.trim().toLowerCase();
    if (item.length === 0) {
      continue;
    }
    if (item === host) {
      return '';
    }
    if (item.startsWith('*.') && host.endsWith(item.substring(1))) {
      return '';
    }
  }
  return 'host';
}

export interface LookupResult {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

interface YoudaoL {
  i?: string | string[];
}

interface YoudaoTr {
  l?: YoudaoL;
}

interface YoudaoTrs {
  tr?: YoudaoTr[];
}

interface YoudaoWord {
  ukphone?: string;
  usphone?: string;
  trs?: YoudaoTrs[];
}

interface YoudaoEc {
  word?: YoudaoWord[];
}

interface YoudaoEeWord {
  trs?: YoudaoTrs[];
}

interface YoudaoEe {
  word?: YoudaoEeWord | YoudaoEeWord[];
}

interface YoudaoRoot {
  ec?: YoudaoEc;
  ee?: YoudaoEe;
}

// 把 {word} 换成编码后的单词；模板没有占位符时自动补 q 参数
export function lookupUrlFor(template: string, word: string): string {
  const base = template.trim().length > 0 ? template.trim() : DEFAULT_LOOKUP_URL;
  const encoded = encodeURIComponent(word.trim());
  if (base.includes('{word}')) {
    return base.replace('{word}', encoded);
  }
  const sep = base.includes('?') ? '&' : '?';
  return `${base}${sep}q=${encoded}`;
}

function textOf(value: string | string[] | undefined): string {
  if (typeof value === 'string') {
    return value;
  }
  if (Array.isArray(value)) {
    const parts: string[] = [];
    for (const item of value) {
      if (item.length > 0) {
        parts.push(item);
      }
    }
    return parts.join('；');
  }
  return '';
}

function firstEnglishDefinition(ee: YoudaoEe | undefined): string {
  if (!ee || !ee.word) {
    return '';
  }
  let word: YoudaoEeWord | undefined = undefined;
  if (Array.isArray(ee.word)) {
    word = ee.word.length > 0 ? ee.word[0] : undefined;
  } else {
    word = ee.word;
  }
  if (!word || !word.trs || word.trs.length === 0) {
    return '';
  }
  const trs = word.trs[0].tr;
  if (!trs || trs.length === 0) {
    return '';
  }
  const line = trs[0].l;
  return line ? textOf(line.i) : '';
}

// 解析有道 jsonapi 返回；结构不符时返回 null，由调用方提示无法解析
export function parseYoudaoJson(text: string, fallbackWord: string): LookupResult | null {
  let root: YoudaoRoot | null = null;
  try {
    root = JSON.parse(text) as YoudaoRoot;
  } catch (error) {
    return null;
  }
  if (!root || !root.ec || !root.ec.word || root.ec.word.length === 0) {
    return null;
  }
  const entry = root.ec.word[0];
  const lines: string[] = [];
  if (entry.trs) {
    for (const group of entry.trs) {
      if (!group.tr) {
        continue;
      }
      for (const tr of group.tr) {
        if (!tr.l) {
          continue;
        }
        const line = textOf(tr.l.i);
        if (line.length > 0) {
          lines.push(line);
        }
      }
    }
  }
  if (lines.length === 0) {
    return null;
  }
  let pos = '';
  const first = lines[0];
  const space = first.indexOf(' ');
  if (space > 0 && space <= 5) {
    const token = first.substring(0, space);
    if (token.endsWith('.')) {
      pos = token;
    }
  }
  // 例句取第一条中英双语例句的英文原文
  let example = '';
  const match = text.match(new RegExp('"sentence":"([^"]*)"'));
  if (match !== null && match.length > 1) {
    example = match[1].replace(new RegExp('\\\\"', 'g'), '"');
  }
  return {
    word: fallbackWord.trim(),
    ipa: entry.ukphone && entry.ukphone.length > 0 ? `/${entry.ukphone}/` : '',
    ipaUs: entry.usphone && entry.usphone.length > 0 ? `/${entry.usphone}/` : '',
    pos: pos,
    meaning: firstEnglishDefinition(root.ee),
    meaningCn: lines.join('\n'),
    example: example
  };
}

// ── 剑桥词典（HTML）──────────────────────────────────────────

interface CambridgePhonetic {
  label: string;
  ipa: string;
}

// 按 region 切出每个 dpron-i 块，块尾到下一个 uk / us 块开头为止
function regionChunks(html: string, region: string): string[] {
  const marker = `class="${region} dpron-i`;
  const chunks: string[] = [];
  let from = 0;
  while (from < html.length) {
    const start = html.indexOf(marker, from);
    if (start < 0) {
      break;
    }
    let end = html.length;
    const nextUk = html.indexOf('class="uk dpron-i', start + marker.length);
    const nextUs = html.indexOf('class="us dpron-i', start + marker.length);
    if (nextUk >= 0 && nextUk < end) {
      end = nextUk;
    }
    if (nextUs >= 0 && nextUs < end) {
      end = nextUs;
    }
    chunks.push(html.substring(start, end));
    from = start + marker.length;
  }
  return chunks;
}

// 从 chunk 的 from 位置往后找第一个 class="ipa..." 的文本
function ipaAfter(chunk: string, from: number): string {
  const at = chunk.indexOf('class="ipa', from);
  if (at < 0) {
    return '';
  }
  const open = chunk.indexOf('>', at);
  if (open < 0) {
    return '';
  }
  const close = chunk.indexOf('<', open + 1);
  if (close < 0) {
    return '';
  }
  return chunk.substring(open + 1, close).trim();
}

// 收集块内每一组（strong / weak 标签，音标）
function phoneticsIn(chunk: string): CambridgePhonetic[] {
  const list: CambridgePhonetic[] = [];
  let from = 0;
  while (from < chunk.length) {
    const lab = chunk.indexOf('class="lab dlab', from);
    if (lab < 0) {
      break;
    }
    const open = chunk.indexOf('>', lab);
    const close = open >= 0 ? chunk.indexOf('<', open + 1) : -1;
    if (open < 0 || close < 0) {
      break;
    }
    const label = chunk.substring(open + 1, close).trim();
    const ipa = ipaAfter(chunk, close);
    if (ipa.length > 0) {
      list.push({ label: label, ipa: ipa });
    }
    from = close + 1;
  }
  return list;
}

// 一个口音的音标：有 strong 就取 strong，否则取第一组；没有标签时取块内第一个音标
function regionIpa(html: string, region: string): string {
  let fallback = '';
  for (const chunk of regionChunks(html, region)) {
    const list = phoneticsIn(chunk);
    if (list.length === 0) {
      if (fallback.length === 0) {
        fallback = ipaAfter(chunk, 0);
      }
      continue;
    }
    for (const item of list) {
      if (item.label.toLowerCase() === 'strong') {
        return item.ipa;
      }
    }
    if (fallback.length === 0) {
      fallback = list[0].ipa;
    }
  }
  return fallback;
}

function stripTags(text: string): string {
  let out = '';
  let i = 0;
  while (i < text.length) {
    const ch = text.charAt(i);
    if (ch === '<') {
      const close = text.indexOf('>', i);
      if (close < 0) {
        break;
      }
      i = close + 1;
    } else {
      out += ch;
      i += 1;
    }
  }
  return out;
}

// 取 class 元素的文本；释义与例句节点内可能还有行内标签，先剥标签再压空白
function classText(html: string, cls: string): string {
  const at = html.indexOf(`class="${cls}`);
  if (at < 0) {
    return '';
  }
  const open = html.indexOf('>', at);
  if (open < 0) {
    return '';
  }
  const close = html.indexOf('</span>', open);
  if (close < 0) {
    return '';
  }
  return stripTags(html.substring(open + 1, close)).replace(/\s+/g, ' ').trim();
}

// 解析剑桥词条页：英美音标各自 strong 优先，词性 / 释义 / 例句只取第一条
export function parseCambridgeHtml(html: string, fallbackWord: string): LookupResult | null {
  const uk = regionIpa(html, 'uk');
  const us = regionIpa(html, 'us');
  if (uk.length === 0 && us.length === 0) {
    return null;
  }
  const cleanUk = uk.replace(/\//g, '');
  const cleanUs = us.replace(/\//g, '');
  return {
    word: fallbackWord.trim(),
    ipa: cleanUk.length > 0 ? `/${cleanUk}/` : '',
    ipaUs: cleanUs.length > 0 ? `/${cleanUs}/` : '',
    pos: classText(html, 'pos dpos'),
    meaning: classText(html, 'def ddef_d db'),
    meaningCn: '',
    example: classText(html, 'eg deg')
  };
}
