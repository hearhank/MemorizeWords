import { DictEntry, normWord } from '../model/Models';

function pushUnique(list: string[], value: string): void {
  if (value.length > 0 && !list.includes(value)) {
    list.push(value);
  }
}

// 根据常见词尾变化反推可能的原形，用于搜索 used/books 这类未收录的变形词
export function baseCandidates(word: string): string[] {
  const w = normWord(word);
  const out: string[] = [];
  if (w.length < 3) {
    return out;
  }
  if (w.endsWith('ies')) {
    pushUnique(out, w.slice(0, w.length - 3) + 'y');
  }
  if (w.endsWith('ied')) {
    pushUnique(out, w.slice(0, w.length - 3) + 'y');
  }
  if (w.endsWith('ing') && w.length > 4) {
    pushUnique(out, w.slice(0, w.length - 3));
    pushUnique(out, w.slice(0, w.length - 3) + 'e');
    if (w.charAt(w.length - 4) === w.charAt(w.length - 5)) {
      pushUnique(out, w.slice(0, w.length - 4));
    }
  }
  if (w.endsWith('ed') && w.length > 3) {
    pushUnique(out, w.slice(0, w.length - 2));
    pushUnique(out, w.slice(0, w.length - 1));
    if (w.charAt(w.length - 3) === w.charAt(w.length - 4)) {
      pushUnique(out, w.slice(0, w.length - 3));
    }
  }
  if (w.endsWith('es') && w.length > 3) {
    pushUnique(out, w.slice(0, w.length - 2));
    pushUnique(out, w.slice(0, w.length - 1));
  }
  if (w.endsWith('s') && !w.endsWith('ss') && w.length > 2) {
    pushUnique(out, w.slice(0, w.length - 1));
  }
  return out;
}

// 判断变形词相对原形属于哪种词尾：s/es/ed/ing
export function suffixFor(word: string, base: string): string {
  const w = normWord(word);
  const b = normWord(base);
  if (b.length === 0) {
    return '';
  }
  const last = b.charAt(b.length - 1);
  if (w === b + 's' || (b.endsWith('y') && w === b.slice(0, b.length - 1) + 'ies')) {
    return 's';
  }
  if (w === b + 'es') {
    return 'es';
  }
  if (w === b + 'ed' || (b.endsWith('e') && w === b + 'd') ||
    (b.endsWith('y') && w === b.slice(0, b.length - 1) + 'ied') || w === b + last + 'ed') {
    return 'ed';
  }
  if (w === b + 'ing' || (b.endsWith('e') && w === b.slice(0, b.length - 1) + 'ing') ||
    w === b + last + 'ing') {
    return 'ing';
  }
  return '';
}

function coreOf(ipa: string): string {
  const trimmed = ipa.trim();
  if (trimmed.startsWith('/') && trimmed.endsWith('/') && trimmed.length > 1) {
    return trimmed.slice(1, trimmed.length - 1);
  }
  return trimmed;
}

function endsWithAny(core: string, endings: string[]): boolean {
  for (const ending of endings) {
    if (core.endsWith(ending)) {
      return true;
    }
  }
  return false;
}

// 在原形音标后追加词尾读音，规则基于最后一个音素是否清辅音/咝音
export function deriveIpa(baseIpa: string, suffix: string): string {
  const trimmed = baseIpa.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const wrapped = trimmed.startsWith('/') && trimmed.endsWith('/') && trimmed.length > 1;
  const core = coreOf(trimmed);
  let tail = '';
  if (suffix === 's' || suffix === 'es') {
    if (endsWithAny(core, ['s', 'z', 'ʃ', 'ʒ', 'tʃ', 'dʒ'])) {
      tail = 'ɪz';
    } else if (endsWithAny(core, ['p', 't', 'k', 'f', 'θ'])) {
      tail = 's';
    } else {
      tail = 'z';
    }
  } else if (suffix === 'ed') {
    if (endsWithAny(core, ['t', 'd'])) {
      tail = 'ɪd';
    } else if (endsWithAny(core, ['p', 'k', 'f', 'θ', 's', 'ʃ', 'tʃ'])) {
      tail = 't';
    } else {
      tail = 'd';
    }
  } else if (suffix === 'ing') {
    tail = 'ɪŋ';
  } else {
    return trimmed;
  }
  return wrapped ? `/${core}${tail}/` : `${core}${tail}`;
}

export function derivedIpa(base: DictEntry, word: string, accent: string): string {
  const suffix = suffixFor(word, base.word);
  if (suffix.length === 0) {
    return '';
  }
  const source = accent === 'us' && base.ipaUs.length > 0 ? base.ipaUs : base.ipa;
  return deriveIpa(source, suffix);
}
