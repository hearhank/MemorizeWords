import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import {
  CARD_STATUS_DONE,
  CARD_STATUS_EMPTY,
  CARD_STATUS_MISSING,
  CARD_STATUS_READY,
  CardSnapshot,
  CardWord,
  emptyCardSnapshot
} from '../logic/CardData';

const ACTIVE_SNAPSHOT_FILE: string = 'card-snapshot.json';
const FORM_SNAPSHOT_PREFIX: string = 'card-snapshot-';
const FORMS_FILE: string = 'card-forms.json';
const BINDINGS_FILE: string = 'card-form-users.json';
const ROTATE_PREFIX: string = 'card-rotate-';
const HOUR_MS: number = 60 * 60 * 1000;

// 单词卡轮播状态：index 为当前词，at 为上次推进时间；key 变化时从头开始
interface RotateState {
  key: string;
  index: number;
  at: number;
}

// 卡片进程与主应用共享 filesDir：当前快照、每张卡自己的快照、卡片绑定的用户
export class CardService {
  static cardData(snapshot: CardSnapshot, word?: CardWord): Record<string, string | number> {
    return {
      'status': snapshot.status,
      'due': snapshot.due,
      'newCount': snapshot.newCount,
      'rounds': snapshot.rounds,
      'maxRounds': snapshot.maxRounds,
      'progress': snapshot.progress,
      'streak': snapshot.streak,
      'wordKey': word ? word.w : snapshot.wordKey,
      'word': word ? word.w : snapshot.word,
      'ipa': word ? word.i : snapshot.ipa,
      'pos': word ? word.p : snapshot.pos,
      'meaning': word ? word.m : snapshot.meaning,
      'buckets': snapshot.buckets,
      'libraryName': snapshot.libraryName,
      'uiLanguage': snapshot.uiLanguage
    };
  }

  // 按时间（每小时）或用户点击推进轮播，返回当前应展示的单词
  static chooseWord(context: common.Context, formId: string, snapshot: CardSnapshot,
    now: number, clickNext: boolean): CardWord | undefined {
    const words = CardService.parseWords(snapshot.wordsJson);
    if (words.length === 0) {
      return undefined;
    }
    let index = 0;
    let at = now;
    const state = CardService.readRotate(context, formId);
    if (state !== null && state.key === snapshot.rotationKey) {
      index = state.index;
      at = state.at;
      if (clickNext) {
        index = (index + 1) % words.length;
        at = now;
      } else {
        const hours = Math.floor((now - at) / HOUR_MS);
        if (hours > 0) {
          index = (index + hours) % words.length;
          at = at + hours * HOUR_MS;
        }
      }
    }
    if (index < 0 || index >= words.length) {
      index = 0;
    }
    CardService.writeRotate(context, formId, { key: snapshot.rotationKey, index: index, at: at });
    return words[index];
  }

  // 新添加的卡片、未绑定的卡片都读当前用户的快照
  static readActiveSnapshot(context: common.Context): CardSnapshot {
    return CardService.readFile(`${context.filesDir}/${ACTIVE_SNAPSHOT_FILE}`);
  }

  // 卡片刷新优先读自己的快照，没有时退回当前快照
  static readSnapshotFor(context: common.Context, formId: string): CardSnapshot {
    if (formId.length > 0) {
      const path = `${context.filesDir}/${FORM_SNAPSHOT_PREFIX}${formId}.json`;
      if (fs.accessSync(path)) {
        return CardService.readFile(path);
      }
    }
    return CardService.readActiveSnapshot(context);
  }

  static writeActiveSnapshot(context: common.Context, snapshot: CardSnapshot): void {
    CardService.writeSnapshotFile(`${context.filesDir}/${ACTIVE_SNAPSHOT_FILE}`, snapshot);
  }

  // 写入这张卡自己的快照并推送刷新；推送前按轮播状态选出当前单词
  static pushForm(context: common.Context, formId: string, snapshot: CardSnapshot): void {
    CardService.writeSnapshotFile(`${context.filesDir}/${FORM_SNAPSHOT_PREFIX}${formId}.json`, snapshot);
    const word = CardService.chooseWord(context, formId, snapshot, Date.now(), false);
    const data = CardService.cardData(snapshot, word);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(data)).catch(() => {
    });
  }

  static formIds(context: common.Context): string[] {
    try {
      const path = `${context.filesDir}/${FORMS_FILE}`;
      if (!fs.accessSync(path)) {
        return [];
      }
      const raw = fs.readTextSync(path);
      if (raw.length === 0) {
        return [];
      }
      return JSON.parse(raw) as string[];
    } catch (error) {
      return [];
    }
  }

  static rememberFormId(context: common.Context, formId: string): void {
    if (formId.length === 0) {
      return;
    }
    const ids = CardService.formIds(context);
    if (ids.includes(formId)) {
      return;
    }
    ids.push(formId);
    CardService.writeText(`${context.filesDir}/${FORMS_FILE}`, JSON.stringify(ids));
  }

  static forgetFormId(context: common.Context, formId: string): void {
    const ids = CardService.formIds(context).filter((id: string) => id !== formId);
    CardService.writeText(`${context.filesDir}/${FORMS_FILE}`, JSON.stringify(ids));
    CardService.bindFormUser(context, formId, '');
    try {
      fs.unlinkSync(`${context.filesDir}/${FORM_SNAPSHOT_PREFIX}${formId}.json`);
    } catch (error) {
    }
    try {
      fs.unlinkSync(`${context.filesDir}/${ROTATE_PREFIX}${formId}.json`);
    } catch (error) {
    }
  }

  // 绑定为空字符串表示跟随当前用户
  static bindFormUser(context: common.Context, formId: string, userId: string): void {
    if (formId.length === 0) {
      return;
    }
    const current = CardService.bindings(context);
    const next: Record<string, string> = {};
    for (const key of Object.keys(current)) {
      if (key !== formId) {
        next[key] = current[key];
      }
    }
    if (userId.length > 0) {
      next[formId] = userId;
    }
    CardService.writeText(`${context.filesDir}/${BINDINGS_FILE}`, JSON.stringify(next));
  }

  static userForForm(context: common.Context, formId: string): string {
    const map = CardService.bindings(context);
    const value = map[formId];
    return value ? value : '';
  }

  static bindings(context: common.Context): Record<string, string> {
    try {
      const path = `${context.filesDir}/${BINDINGS_FILE}`;
      if (!fs.accessSync(path)) {
        return {};
      }
      const raw = fs.readTextSync(path);
      if (raw.length === 0) {
        return {};
      }
      return JSON.parse(raw) as Record<string, string>;
    } catch (error) {
      return {};
    }
  }

  private static readFile(path: string): CardSnapshot {
    try {
      if (!fs.accessSync(path)) {
        return emptyCardSnapshot();
      }
      const raw = fs.readTextSync(path);
      if (raw.length === 0) {
        return emptyCardSnapshot();
      }
      return CardService.normalize(JSON.parse(raw) as CardSnapshot);
    } catch (error) {
      return emptyCardSnapshot();
    }
  }

  private static writeSnapshotFile(path: string, snapshot: CardSnapshot): void {
    try {
      CardService.writeText(path, JSON.stringify(snapshot));
    } catch (error) {
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, text);
    fs.closeSync(file);
  }

  private static parseWords(json: string): CardWord[] {
    if (json.length === 0) {
      return [];
    }
    try {
      const list = JSON.parse(json) as CardWord[];
      if (!Array.isArray(list)) {
        return [];
      }
      const words: CardWord[] = [];
      for (const item of list) {
        if (!item || typeof item.w !== 'string' || item.w.length === 0) {
          continue;
        }
        words.push({
          w: item.w,
          i: typeof item.i === 'string' ? item.i : '',
          p: typeof item.p === 'string' ? item.p : '',
          m: typeof item.m === 'string' ? item.m : ''
        });
      }
      return words;
    } catch (error) {
      return [];
    }
  }

  private static readRotate(context: common.Context, formId: string): RotateState | null {
    if (formId.length === 0) {
      return null;
    }
    try {
      const path = `${context.filesDir}/${ROTATE_PREFIX}${formId}.json`;
      if (!fs.accessSync(path)) {
        return null;
      }
      const raw = fs.readTextSync(path);
      if (raw.length === 0) {
        return null;
      }
      const value = JSON.parse(raw) as RotateState;
      return {
        key: value.key ? value.key : '',
        index: CardService.count(value.index),
        at: CardService.count(value.at)
      };
    } catch (error) {
      return null;
    }
  }

  private static writeRotate(context: common.Context, formId: string, state: RotateState): void {
    if (formId.length === 0) {
      return;
    }
    try {
      CardService.writeText(`${context.filesDir}/${ROTATE_PREFIX}${formId}.json`, JSON.stringify(state));
    } catch (error) {
    }
  }

  private static normalize(value: CardSnapshot): CardSnapshot {
    const status = CardService.validStatus(value.status) ? value.status : CARD_STATUS_MISSING;
    return {
      status: status,
      userName: value.userName ? value.userName : '',
      due: CardService.count(value.due),
      newCount: CardService.count(value.newCount),
      rounds: CardService.count(value.rounds),
      maxRounds: CardService.count(value.maxRounds),
      progress: Math.min(100, CardService.count(value.progress)),
      streak: CardService.count(value.streak),
      wordKey: value.wordKey ? value.wordKey : '',
      word: value.word ? value.word : '',
      ipa: value.ipa ? value.ipa : '',
      pos: value.pos ? value.pos : '',
      meaning: value.meaning ? value.meaning : '',
      wordsJson: value.wordsJson ? value.wordsJson : '',
      rotationKey: value.rotationKey ? value.rotationKey : '',
      buckets: value.buckets ? value.buckets : '',
      libraryName: value.libraryName ? value.libraryName : '',
      uiLanguage: value.uiLanguage ? value.uiLanguage : 'en'
    };
  }

  private static validStatus(status: string): boolean {
    return status === CARD_STATUS_READY || status === CARD_STATUS_DONE ||
      status === CARD_STATUS_EMPTY || status === CARD_STATUS_MISSING;
  }

  private static count(value: number): number {
    if (!Number.isFinite(value) || value <= 0) {
      return 0;
    }
    return Math.floor(value);
  }
}
