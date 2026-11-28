import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { Cursor, Library, Unit, newId, normWord } from '../../model/Models';
import { SEED_UNITS } from '../../data/SeedData';
import { userLibraries, findEntry } from '../../logic/Scheduler';
import {
  LibraryPack,
  LibraryPackIndex,
  LibraryPackMeta,
  PACK_INDEX_FILE,
  libraryFromPack,
  packFileName
} from '../../logic/LibraryPacks';
import { StoreHost } from './StoreHost';

export interface LibraryImportReport {
  libraryId: string;
  libraryName: string;
  unitCount: number;
  wordCount: number;
  duplicates: number;
  missing: string[];
  skipped: number;
  empty: boolean;
}

function isSpellingLine(line: string): boolean {
  if (line.length === 0 || line.length > 60) {
    return false;
  }
  const first = line.charCodeAt(0);
  const firstIsLetter = (first >= 65 && first <= 90) || (first >= 97 && first <= 122);
  if (!firstIsLetter) {
    return false;
  }
  for (let i = 0; i < line.length; i++) {
    const char = line.charAt(i);
    const code = line.charCodeAt(i);
    const isLetter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
    if (!isLetter && char !== '\'' && char !== '-' && char !== ' ') {
      return false;
    }
  }
  return true;
}

function fileBaseName(name: string): string {
  const dot = name.lastIndexOf('.');
  const base = dot > 0 ? name.substring(0, dot) : name;
  return base.length > 0 ? base : 'Imported';
}

// 词库与单元管理、词表导入解析
export class LibraryStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  createStarterLibrary(userId: string): string {
    const libraryId = newId('lib');
    const units: Unit[] = [];
    for (const seedUnit of SEED_UNITS) {
      const words: string[] = [];
      for (const item of seedUnit.words) {
        words.push(item.word);
      }
      units.push({ id: newId('unit'), title: seedUnit.title, words: words });
    }
    let existing = 0;
    for (const library of this.host.state.libraries) {
      if (library.userId === userId && library.name.startsWith('Starter Library')) {
        existing += 1;
      }
    }
    this.host.state.libraries.push({
      id: libraryId,
      userId: userId,
      name: existing === 0 ? 'Starter Library' : `Starter Library ${existing + 1}`,
      units: units
    });
    this.touchLibraries();
    return libraryId;
  }

  async addStarterLibrary(userId: string): Promise<void> {
    this.createStarterLibrary(userId);
    await this.host.persist();
  }

  private readRawFile(file: string): string | null {
    const context = this.host.context;
    if (!context) {
      return null;
    }
    try {
      const bytes = context.resourceManager.getRawFileContentSync(file);
      return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
    } catch (error) {
      return null;
    }
  }

  // 选择器只需要库名与规模，词表在真正添加时再读，避免启动时解析一万条
  builtinPacks(): LibraryPackMeta[] {
    const text = this.readRawFile(PACK_INDEX_FILE);
    if (text === null) {
      return [];
    }
    try {
      const parsed = JSON.parse(text) as LibraryPackIndex;
      return parsed.packs ? parsed.packs : [];
    } catch (error) {
      return [];
    }
  }

  createBuiltinLibrary(userId: string, packId: string): boolean {
    const text = this.readRawFile(packFileName(packId));
    if (text === null) {
      return false;
    }
    let pack: LibraryPack;
    try {
      pack = JSON.parse(text) as LibraryPack;
    } catch (error) {
      return false;
    }
    if (!pack.units || pack.units.length === 0) {
      return false;
    }
    const chinese = this.host.state.settings.uiLanguage === 'zh';
    this.host.state.libraries.push(libraryFromPack(pack, userId, newId('lib'), chinese));
    this.touchLibraries();
    return true;
  }

  async deleteLibrary(libraryId: string): Promise<void> {
    this.host.state.libraries = this.host.state.libraries.filter((l: Library) => l.id !== libraryId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.libraryId !== libraryId);
    this.touchLibraries();
    await this.host.persist();
  }

  async renameLibrary(libraryId: string, name: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (library) {
      library.name = name.trim().length > 0 ? name.trim() : 'Library';
      this.touchLibraries();
      await this.host.persist();
    }
  }

  private findLibrary(libraryId: string): Library | undefined {
    return this.host.state.libraries.find((l: Library) => l.id === libraryId);
  }

  // 词库内容变更统一入口：卡片快照与 libraries 脏标记必须成对，避免漏标导致词库不落库
  private touchLibraries(): void {
    this.host.markCardDirty();
    this.host.markLibrariesDirty();
  }

  async addUnit(libraryId: string, title: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const clean = title.trim();
    library.units.push({
      id: newId('unit'),
      title: clean.length > 0 ? clean : 'Unit',
      words: []
    });
    this.touchLibraries();
    await this.host.persist();
  }

  async renameUnit(libraryId: string, unitId: string, title: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (unit) {
      const clean = title.trim();
      unit.title = clean.length > 0 ? clean : 'Unit';
      this.touchLibraries();
      await this.host.persist();
    }
  }

  async deleteUnit(libraryId: string, unitId: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    library.units = library.units.filter((u: Unit) => u.id !== unitId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.unitId !== unitId);
    this.touchLibraries();
    await this.host.persist();
  }

  async addWordsToUnit(libraryId: string, unitId: string, words: string[]): Promise<number> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return 0;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (!unit) {
      return 0;
    }
    let added = 0;
    for (const raw of words) {
      const clean = raw.trim();
      if (clean.length === 0) {
        continue;
      }
      const key = normWord(clean);
      if (unit.words.some((w: string) => normWord(w) === key)) {
        continue;
      }
      unit.words.push(clean);
      added += 1;
    }
    if (added > 0) {
      this.touchLibraries();
      await this.host.persist();
    }
    return added;
  }

  async removeWordFromUnit(libraryId: string, unitId: string, spelling: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (!unit) {
      return;
    }
    const key = normWord(spelling);
    unit.words = unit.words.filter((w: string) => normWord(w) !== key);
    this.touchLibraries();
    await this.host.persist();
  }

  async copyLibrary(libraryId: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const units: Unit[] = [];
    for (const unit of library.units) {
      units.push({ id: newId('unit'), title: unit.title, words: unit.words.slice() });
    }
    this.host.state.libraries.push({
      id: newId('lib'),
      userId: library.userId,
      name: `${library.name} Copy`,
      units: units
    });
    this.touchLibraries();
    await this.host.persist();
  }

  async mergeLibrary(sourceId: string, targetId: string): Promise<void> {
    if (sourceId === targetId) {
      return;
    }
    const source = this.findLibrary(sourceId);
    const target = this.findLibrary(targetId);
    if (!source || !target || source.userId !== target.userId) {
      return;
    }
    for (const unit of source.units) {
      const existing = target.units.find((u: Unit) => u.title === unit.title);
      if (existing) {
        for (const word of unit.words) {
          const key = normWord(word);
          if (!existing.words.some((w: string) => normWord(w) === key)) {
            existing.words.push(word);
          }
        }
      } else {
        target.units.push({ id: newId('unit'), title: unit.title, words: unit.words.slice() });
      }
    }
    this.host.state.libraries = this.host.state.libraries.filter((l: Library) => l.id !== sourceId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.libraryId !== sourceId);
    this.touchLibraries();
    await this.host.persist();
  }

  missingWordsFor(libraryId: string): string[] {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return [];
    }
    const missing: string[] = [];
    const seen = new Set<string>();
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        if (!findEntry(this.host.state, spelling)) {
          missing.push(spelling);
        }
      }
    }
    return missing;
  }

  // 所有用户词库中出现、但词典还没收录的词和短语，跨词库与跨用户去重
  missingWordsForAllLibraries(): string[] {
    const missing: string[] = [];
    const seen = new Set<string>();
    for (const library of this.host.state.libraries) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (seen.has(key)) {
            continue;
          }
          seen.add(key);
          if (!findEntry(this.host.state, spelling)) {
            missing.push(spelling);
          }
        }
      }
    }
    missing.sort((a: string, b: string) => a.localeCompare(b));
    return missing;
  }

  parseImport(text: string, fileName: string, userId: string, appendLibraryId: string): LibraryImportReport {
    const lines = text.replace(/\r/g, '').split('\n');
    const unitTitles: string[] = [];
    const unitWords: string[][] = [];
    let currentTitle = 'Imported';
    let currentWords: string[] = [];
    let skipped = 0;
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('###')) {
        if (currentWords.length > 0) {
          unitTitles.push(currentTitle);
          unitWords.push(currentWords);
        }
        currentTitle = line.substring(3).trim();
        if (currentTitle.length === 0) {
          currentTitle = 'Unit';
        }
        currentWords = [];
      } else if (isSpellingLine(line)) {
        currentWords.push(line);
      } else {
        skipped += 1;
      }
    }
    if (currentWords.length > 0) {
      unitTitles.push(currentTitle);
      unitWords.push(currentWords);
    }

    const existingKeys: string[] = [];
    for (const library of userLibraries(this.host.state, userId)) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (!existingKeys.includes(key)) {
            existingKeys.push(key);
          }
        }
      }
    }

    let duplicates = 0;
    const missing: string[] = [];
    const newUnits: Unit[] = [];
    let wordCount = 0;
    for (let i = 0; i < unitTitles.length; i++) {
      const words: string[] = [];
      for (const spelling of unitWords[i]) {
        const key = normWord(spelling);
        if (existingKeys.includes(key) || words.some((s: string) => normWord(s) === key)) {
          duplicates += 1;
          continue;
        }
        words.push(spelling);
        wordCount += 1;
        if (!findEntry(this.host.state, spelling) && !missing.includes(spelling)) {
          missing.push(spelling);
        }
      }
      if (words.length > 0) {
        newUnits.push({ id: newId('unit'), title: unitTitles[i], words: words });
      }
    }

    if (newUnits.length === 0) {
      return {
        libraryId: '',
        libraryName: '',
        unitCount: 0,
        wordCount: 0,
        duplicates: duplicates,
        missing: missing,
        skipped: skipped,
        empty: true
      };
    }

    let library = this.host.state.libraries.find((l: Library) =>
      l.id === appendLibraryId && l.userId === userId);
    if (!library) {
      const libraryId = newId('lib');
      library = {
        id: libraryId,
        userId: userId,
        name: fileBaseName(fileName),
        units: []
      };
      this.host.state.libraries.push(library);
    }
    for (const unit of newUnits) {
      library.units.push(unit);
    }
    this.touchLibraries();
    return {
      libraryId: library.id,
      libraryName: library.name,
      unitCount: newUnits.length,
      wordCount: wordCount,
      duplicates: duplicates,
      missing: missing,
      skipped: skipped,
      empty: false
    };
  }

  async applyImport(report: LibraryImportReport): Promise<void> {
    if (!report.empty) {
      this.host.state.dirtySinceBackup = true;
      await this.host.persist();
      this.host.publishCard();
    }
  }
}
