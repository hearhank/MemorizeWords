import { AppState, UserProfile } from '../../model/Models';
import { seedDictionary } from '../../data/SeedData';
import {
  DOMAIN_DICTIONARY, DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  DictionaryBundle, SettingsBundle, UserWordsBundle, UsersBundle,
  applyDictionary, applySettings, applyUserWords, applyUsers, mergeUserWordsIntoSystem
} from '../../logic/BackupBundle';
import { StoreHost } from './StoreHost';

// 分区导入的原始文本：按域各存一份，空串表示备份里没有这一域
export interface ImportedBundle {
  dictionaryText: string;
  userWordsText: string;
  usersText: string;
  settingsText: string;
}

// 分区备份的应用层：按域覆盖本地数据，可选把用户词库并进系统词库
export class BackupStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  async applyBundle(bundle: ImportedBundle, domains: string[], mergeToSystem: boolean): Promise<boolean> {
    const state = this.host.state;
    try {
      if (domains.includes(DOMAIN_DICTIONARY) && bundle.dictionaryText.length > 0) {
        applyDictionary(state, JSON.parse(bundle.dictionaryText) as DictionaryBundle);
      }
      if (domains.includes(DOMAIN_USERWORDS) && bundle.userWordsText.length > 0) {
        applyUserWords(state, JSON.parse(bundle.userWordsText) as UserWordsBundle);
      }
      if (domains.includes(DOMAIN_USERS) && bundle.usersText.length > 0) {
        applyUsers(state, JSON.parse(bundle.usersText) as UsersBundle);
      }
      if (domains.includes(DOMAIN_SETTINGS) && bundle.settingsText.length > 0) {
        applySettings(state, JSON.parse(bundle.settingsText) as SettingsBundle);
      }
    } catch (error) {
      return false;
    }
    if (mergeToSystem) {
      mergeUserWordsIntoSystem(state);
    }
    if (state.dictionary.length === 0) {
      state.dictionary = seedDictionary();
    }
    if (!state.activeUserId || !state.users.some((u: UserProfile) => u.id === state.activeUserId)) {
      state.activeUserId = state.users.length > 0 ? state.users[0].id : '';
    }
    // 备份里可能带着导出时的未完成会话，导入后不再恢复
    state.sessionSnapshot = '';
    state.quizSnapshot = '';
    state.practiceSnapshot = '';
    state.dirtySinceBackup = true;
    this.host.session = null;
    this.host.quiz = null;
    await this.host.rebuildDatabase();
    this.host.publishCard();
    return true;
  }
}
