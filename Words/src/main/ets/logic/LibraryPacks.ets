import { Library, Unit, newId } from '../model/Models';

// 内置分级词库包：随包只保存拼写引用，释义、音标、词性一律来自系统词库
export interface PackUnit {
  title: string;
  words: string[];
}

export interface LibraryPack {
  id: string;
  nameEn: string;
  nameZh: string;
  units: PackUnit[];
}

export interface LibraryPackMeta {
  id: string;
  nameEn: string;
  nameZh: string;
  units: number;
  words: number;
}

export interface LibraryPackIndex {
  packs: LibraryPackMeta[];
}

export const PACK_INDEX_FILE: string = 'library_packs.json';
// 新用户首次建档时自动获得的词库
export const FIRST_PACK_ID: string = 'level-01';

export function packFileName(packId: string): string {
  const dash = packId.lastIndexOf('-');
  const tail = dash >= 0 ? packId.substring(dash + 1) : packId;
  return `library_${tail}.json`;
}

export function libraryNameOf(pack: LibraryPack, chinese: boolean): string {
  const name = chinese ? pack.nameZh : pack.nameEn;
  return name.length > 0 ? name : pack.id;
}

export function libraryFromPack(pack: LibraryPack, userId: string, libraryId: string,
  chinese: boolean): Library {
  const units: Unit[] = [];
  for (const unit of pack.units) {
    if (unit.words.length === 0) {
      continue;
    }
    units.push({ id: newId('unit'), title: unit.title, words: unit.words.slice() });
  }
  return { id: libraryId, userId: userId, name: libraryNameOf(pack, chinese), units: units };
}
