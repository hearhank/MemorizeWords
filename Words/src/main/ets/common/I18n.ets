import { AppStore } from '../data/AppStore';

export function isChinese(store: AppStore): boolean {
  return store.settings().uiLanguage === 'zh';
}

export function tr(store: AppStore, en: string, zh: string): string {
  return isChinese(store) ? zh : en;
}
