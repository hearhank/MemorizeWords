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
    // 先试去掉 d（used -> use），再去掉 ed，最后处理双写辅音（stopped -> stop）
    pushUnique(out, w.slice(0, w.length - 1));
    pushUnique(out, w.slice(0, w.length - 2));
    if (w.charAt(w.length - 3) === w.charAt(w.length - 4)) {
      pushUnique(out, w.slice(0, w.length - 3));
    }
  }
  if (w.endsWith('es') && w.length > 3) {
    // 先试去掉 s（uses -> use），再去掉 es（boxes -> box）
    pushUnique(out, w.slice(0, w.length - 1));
    pushUnique(out, w.slice(0, w.length - 2));
  }
  // is/us/ss 结尾多为原形（his、bus、glass），不做去 s
  if (w.endsWith('s') && !w.endsWith('ss') && !w.endsWith('us') && !w.endsWith('is') && w.length > 2) {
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

// 不规则变形：变形 -> [原形, 形态类型]；类型用于生成“某词的过去式”这类提示
let irregularTable: Map<string, string[]> | null = null;

function irregulars(): Map<string, string[]> {
  if (irregularTable !== null) {
    return irregularTable;
  }
  const rows: string[][] = [
    ['am', 'be', 'verb'], ['is', 'be', 'verb'], ['are', 'be', 'verb'],
    ['was', 'be', 'past'], ['were', 'be', 'past'], ['been', 'be', 'participle'],
    ['being', 'be', 'ing'],
    ['has', 'have', 'verb'], ['had', 'have', 'past'], ['having', 'have', 'ing'],
    ['does', 'do', 'verb'], ['did', 'do', 'past'], ['done', 'do', 'participle'],
    ['doing', 'do', 'ing'],
    ['goes', 'go', 'verb'], ['went', 'go', 'past'], ['gone', 'go', 'participle'],
    ['going', 'go', 'ing'],
    ['says', 'say', 'verb'], ['said', 'say', 'past'],
    ['made', 'make', 'past'], ['took', 'take', 'past'], ['taken', 'take', 'participle'],
    ['came', 'come', 'past'], ['saw', 'see', 'past'], ['seen', 'see', 'participle'],
    ['got', 'get', 'past'], ['gotten', 'get', 'participle'],
    ['knew', 'know', 'past'], ['known', 'know', 'participle'],
    ['gave', 'give', 'past'], ['given', 'give', 'participle'],
    ['found', 'find', 'past'], ['thought', 'think', 'past'], ['told', 'tell', 'past'],
    ['became', 'become', 'past'], ['left', 'leave', 'past'], ['felt', 'feel', 'past'],
    ['brought', 'bring', 'past'], ['began', 'begin', 'past'], ['begun', 'begin', 'participle'],
    ['kept', 'keep', 'past'], ['held', 'hold', 'past'],
    ['wrote', 'write', 'past'], ['written', 'write', 'participle'],
    ['stood', 'stand', 'past'], ['heard', 'hear', 'past'], ['ran', 'run', 'past'],
    ['ate', 'eat', 'past'], ['eaten', 'eat', 'participle'],
    ['drank', 'drink', 'past'], ['drunk', 'drink', 'participle'],
    ['spoke', 'speak', 'past'], ['spoken', 'speak', 'participle'],
    ['broke', 'break', 'past'], ['broken', 'break', 'participle'],
    ['taught', 'teach', 'past'], ['bought', 'buy', 'past'], ['caught', 'catch', 'past'],
    ['built', 'build', 'past'], ['sent', 'send', 'past'], ['spent', 'spend', 'past'],
    ['won', 'win', 'past'], ['lost', 'lose', 'past'], ['met', 'meet', 'past'],
    ['paid', 'pay', 'past'], ['sat', 'sit', 'past'], ['slept', 'sleep', 'past'],
    ['swam', 'swim', 'past'], ['swum', 'swim', 'participle'],
    ['wore', 'wear', 'past'], ['worn', 'wear', 'participle'],
    ['chose', 'choose', 'past'], ['chosen', 'choose', 'participle'],
    ['drove', 'drive', 'past'], ['driven', 'drive', 'participle'],
    ['fell', 'fall', 'past'], ['fallen', 'fall', 'participle'],
    ['flew', 'fly', 'past'], ['flown', 'fly', 'participle'],
    ['grew', 'grow', 'past'], ['grown', 'grow', 'participle'],
    ['sang', 'sing', 'past'], ['sung', 'sing', 'participle'],
    ['threw', 'throw', 'past'], ['thrown', 'throw', 'participle'],
    ['understood', 'understand', 'past'],
    ['children', 'child', 'plural'], ['men', 'man', 'plural'],
    ['women', 'woman', 'plural'], ['people', 'person', 'plural'],
    ['feet', 'foot', 'plural'], ['teeth', 'tooth', 'plural'],
    ['mice', 'mouse', 'plural'], ['geese', 'goose', 'plural'], ['oxen', 'ox', 'plural'],
    ['knives', 'knife', 'plural'], ['leaves', 'leaf', 'plural'],
    ['lives', 'life', 'plural'], ['wives', 'wife', 'plural'],
    ['wolves', 'wolf', 'plural'], ['shelves', 'shelf', 'plural'],
    ['halves', 'half', 'plural'], ['thieves', 'thief', 'plural'],
    ['analyses', 'analysis', 'plural'], ['criteria', 'criterion', 'plural'],
    ['phenomena', 'phenomenon', 'plural'], ['media', 'medium', 'plural'],
    ['better', 'good', 'comparative'], ['best', 'good', 'superlative'],
    ['worse', 'bad', 'comparative'], ['worst', 'bad', 'superlative'],
    ['further', 'far', 'comparative'], ['farthest', 'far', 'superlative']
  ];
  const table = new Map<string, string[]>();
  for (const row of rows) {
    table.set(row[0], [row[1], row[2]]);
  }
  irregularTable = table;
  return table;
}

// 反查变形词的原形：先查不规则表，再按常见词尾规则逐个校验词库里是否存在
export function resolveBaseForm(word: string, exists: (candidate: string) => boolean): string {
  const w = normWord(word);
  if (w.length < 2) {
    return '';
  }
  const info = irregulars().get(w);
  if (info !== undefined && exists(info[0])) {
    return info[0];
  }
  for (const candidate of baseCandidates(w)) {
    if (exists(candidate)) {
      return candidate;
    }
  }
  return '';
}

// 形态类型：plural/verb（第三人称单数）/past/participle/ing/comparative/superlative
export function formKindOf(word: string, base: string, basePos: string): string {
  const info = irregulars().get(normWord(word));
  if (info !== undefined) {
    return info[1];
  }
  const suffix = suffixFor(word, base);
  if (suffix === 'ing') {
    return 'ing';
  }
  if (suffix === 'ed') {
    return 'past';
  }
  if (suffix === 's' || suffix === 'es') {
    return basePos === 'verb' || basePos === 'v.' ? 'verb' : 'plural';
  }
  return '';
}

export function formLabelEn(kind: string, base: string): string {
  if (kind === 'plural') {
    return `plural of ${base}`;
  }
  if (kind === 'verb') {
    return `third-person singular of ${base}`;
  }
  if (kind === 'past') {
    return `past tense of ${base}`;
  }
  if (kind === 'participle') {
    return `past participle of ${base}`;
  }
  if (kind === 'ing') {
    return `present participle of ${base}`;
  }
  if (kind === 'comparative') {
    return `comparative of ${base}`;
  }
  if (kind === 'superlative') {
    return `superlative of ${base}`;
  }
  return '';
}

export function formLabelZh(kind: string, base: string): string {
  if (kind === 'plural') {
    return `${base} 的复数形式`;
  }
  if (kind === 'verb') {
    return `${base} 的第三人称单数形式`;
  }
  if (kind === 'past') {
    return `${base} 的过去式`;
  }
  if (kind === 'participle') {
    return `${base} 的过去分词`;
  }
  if (kind === 'ing') {
    return `${base} 的现在分词`;
  }
  if (kind === 'comparative') {
    return `${base} 的比较级`;
  }
  if (kind === 'superlative') {
    return `${base} 的最高级`;
  }
  return '';
}

// 用原形词条生成变形词的只读展示词条：释义沿用原形，规则变形的音标按词尾推导
export function derivedEntryFor(base: DictEntry, word: string): DictEntry | undefined {
  const spelling = normWord(word);
  const kind = formKindOf(spelling, base.word, base.pos);
  if (spelling.length === 0 || kind.length === 0) {
    return undefined;
  }
  const suffix = suffixFor(spelling, base.word);
  return {
    word: spelling,
    ipa: suffix.length > 0 ? deriveIpa(base.ipa, suffix) : '',
    ipaUs: suffix.length > 0 ? deriveIpa(base.ipaUs, suffix) : '',
    pos: base.pos,
    meaning: base.meaning,
    meaningCn: base.meaningCn,
    example: '',
    builtin: base.builtin,
    formOf: base.word,
    formEn: formLabelEn(kind, base.word),
    formZh: formLabelZh(kind, base.word)
  };
}
