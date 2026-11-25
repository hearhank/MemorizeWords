import { CardTarget, ItemKind, normWord } from '../model/Models';

const PHONEME_PREFIX = 'phoneme|';

// 收藏项编码：单词沿用原拼写（兼容旧数据），音标加前缀，避免与同名字母/单词冲突
export function pinId(kind: ItemKind, key: string): string {
  if (kind === ItemKind.PHONEME) {
    return `${PHONEME_PREFIX}${key}`;
  }
  return normWord(key);
}

export function parsePin(id: string): CardTarget {
  if (id.startsWith(PHONEME_PREFIX)) {
    return { kind: ItemKind.PHONEME, key: id.substring(PHONEME_PREFIX.length) };
  }
  return { kind: ItemKind.WORD, key: normWord(id) };
}

// 字母卡只用于浏览，不进收藏
export function canPin(kind: ItemKind): boolean {
  return kind === ItemKind.WORD || kind === ItemKind.PHONEME;
}

export function pinTargets(ids: string[]): CardTarget[] {
  const targets: CardTarget[] = [];
  for (const id of ids) {
    if (id.length > 0) {
      targets.push(parsePin(id));
    }
  }
  return targets;
}
