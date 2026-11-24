import { AppStore } from '../data/AppStore';
import { cardShowsChinese } from '../model/Models';

export function isChinese(store: AppStore): boolean {
  return store.settings().uiLanguage === 'zh';
}

export function tr(store: AppStore, en: string, zh: string): string {
  return isChinese(store) ? zh : en;
}

// 卡片文案：仅当“卡片显示中文意思”开启且语言为中文时用中文，学习/练习过程默认全英文
export function cardTr(store: AppStore, en: string, zh: string): string {
  const settings = store.settings();
  return cardShowsChinese(settings.showMeaningCn, settings.uiLanguage) ? zh : en;
}
