import { AppState, UserProfile } from '../../model/Models';
import { seedDictionary } from '../../data/SeedData';
import {
  DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  SettingsBundle, UserBundle, UserWordsBundle, UsersBundle,
  applyImportedSettings, applySettings, applyUserBundle, applyUsers, applyUserWords
} from '../../logic/BackupBundle';
import { StoreHost } from './StoreHost';

// 备份里的一个用户文件：name 是用户名，text 是文件内容
export interface ImportedUserFile {
  name: string;
  text: string;
}

// 分区导入的原始数据：按域各存一份，空串表示备份里没有这一域
export interface ImportedBundle {
  userWordsText: string;
  userFiles: ImportedUserFile[];
  // 旧版单文件用户信息，新备份里为空
  usersText: string;
  settingsText: string;
}

// 分区备份的应用层：按域覆盖本地数据
export class BackupStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  async applyBundle(bundle: ImportedBundle, domains: string[]): Promise<boolean> {
    const state = this.host.state;
    try {
      if (domains.includes(DOMAIN_USERWORDS) && bundle.userWordsText.length > 0) {
        applyUserWords(state, JSON.parse(bundle.userWordsText) as UserWordsBundle);
      }
      if (domains.includes(DOMAIN_USERS)) {
        // 新备份：一个用户一个文件，同名用户就地覆盖，没有就新建
        for (const file of bundle.userFiles) {
          applyUserBundle(state, JSON.parse(file.text) as UserBundle);
        }
        // 老备份：整份用户信息覆盖
        if (bundle.userFiles.length === 0 && bundle.usersText.length > 0) {
          applyUsers(state, JSON.parse(bundle.usersText) as UsersBundle);
        }
      }
      if (domains.includes(DOMAIN_SETTINGS) && bundle.settingsText.length > 0) {
        applySettings(state, JSON.parse(bundle.settingsText) as SettingsBundle);
      }
    } catch (error) {
      return false;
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

  // 首次建档前的「导入配置」：只认备份里的 settings 域，别的域一律不碰。
  // 解析失败与包里没有配置都返回 false，由调用方给一句提示。
  async applySettingsOnly(settingsText: string): Promise<boolean> {
    if (settingsText.length === 0) {
      return false;
    }
    let bundle: SettingsBundle | null = null;
    try {
      bundle = JSON.parse(settingsText) as SettingsBundle;
    } catch (error) {
      return false;
    }
    if (bundle === null || bundle === undefined || bundle.settings === undefined) {
      return false;
    }
    applyImportedSettings(this.host.state, bundle.settings);
    await this.host.save();
    return true;
  }
}
