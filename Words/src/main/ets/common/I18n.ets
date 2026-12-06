import { AppStore } from '../data/AppStore';
import { cardLabelsInChinese } from '../model/Models';

export function isChinese(store: AppStore): boolean {
  return store.settings().uiLanguage === 'zh';
}

export function tr(store: AppStore, en: string, zh: string): string {
  return isChinese(store) ? zh : en;
}

// 卡片文案：标签、按钮与提示是否跟随界面语言，由独立开关控制，与释义语言解耦
export function cardTr(store: AppStore, en: string, zh: string): string {
  const settings = store.settings();
  return cardLabelsInChinese(settings.cardFollowUiLanguage !== false, settings.uiLanguage) ? zh : en;
}
