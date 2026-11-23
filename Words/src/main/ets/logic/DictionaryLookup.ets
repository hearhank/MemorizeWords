export const DEFAULT_LOOKUP_URL = 'https://dict.youdao.com/jsonapi?q={word}';
// 在线查词只接受 https + 白名单域名，避免明文传输和任意地址探测
export const DEFAULT_LOOKUP_HOST = 'dict.youdao.com';
// 响应体上限 512 KB，超过即视为失败
export const LOOKUP_MAX_BYTES: number = 512 * 1024;

// 取出模板里的主机名（去掉 userinfo 与端口），失败返回空串
function hostOf(url: string): string {
  const lower = url.trim().toLowerCase();
  if (!lower.startsWith('https://')) {
    return '';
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
  // 反斜杠、空白与控制字符在不同实现里可能被当作分隔符，直接拒绝以防绕过白名单
  for (let i = 0; i < host.length; i++) {
    const code = host.charCodeAt(i);
    if (host.charAt(i) === '\\' || code <= 32 || code === 127) {
      return '';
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
  return host;
}

// 返回 '' 表示可用；scheme 表示非 https；host 表示域名不在白名单
export function lookupUrlError(template: string, extraHosts: string): string {
  const base = template.trim().length > 0 ? template.trim() : DEFAULT_LOOKUP_URL;
  const host = hostOf(base);
  if (host.length === 0) {
    return 'scheme';
  }
  if (host === DEFAULT_LOOKUP_HOST) {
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
