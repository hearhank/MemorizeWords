// 应用内路由 id 的唯一来源。
// 路由是纯字符串状态机（pages/Index 执行、logic/NavState 决策），
// 常量表的作用是让拼错变成编译错误，而不是运行时静默落到默认分支。

// 启动占位：数据未就绪、尚未决定进入引导页还是主界面
export const ROUTE_BOOT: string = 'boot';
export const ROUTE_ONBOARDING: string = 'onboarding';

export const ROUTE_MAIN: string = 'main';
export const ROUTE_STUDY: string = 'study';
export const ROUTE_PRACTICE: string = 'practice';
export const ROUTE_SOUND_PRACTICE: string = 'sound-practice';
export const ROUTE_WEAK_STUDY: string = 'weak-study';

export const ROUTE_CARD: string = 'card';
export const ROUTE_CARD_DEMO: string = 'card-demo';
export const ROUTE_CARD_CONFIG: string = 'card-config';
export const ROUTE_ROUND_WORDS: string = 'round-words';

export const ROUTE_USER: string = 'user';
export const ROUTE_FAVORITES: string = 'favorites';
export const ROUTE_USER_LIBRARIES: string = 'user-libraries';
export const ROUTE_LIBRARY: string = 'library';
export const ROUTE_LIBRARY_MANAGE: string = 'library-manage';
export const ROUTE_UNIT: string = 'unit';
export const ROUTE_DICTIONARY: string = 'dictionary';
export const ROUTE_REPORT: string = 'report';

export const ROUTE_SETTINGS: string = 'settings';
export const ROUTE_PIN: string = 'pin';
export const ROUTE_MESSAGES: string = 'messages';

// 进设置页的落点：家长密码开着时先进解锁页。
// 这个判断原先在 Index 里被拄了三份（卡片深链、设置按钮、用户页回链）。
export function settingsEntryRoute(pinEnabled: boolean): string {
  return pinEnabled ? ROUTE_PIN : ROUTE_SETTINGS;
}

// 桌面卡片深链参数（AppStorage cardRoute / want memorize_route）的取值。
// 与本文件的路由 id 是两个命名空间：值恰好相同（settings/card-config）但语义不同，
// 改这里不会影响应用内路由，反之亦然。
export const CARD_LINK_WORD: string = 'word';
export const CARD_LINK_CHART: string = 'chart';
export const CARD_LINK_SETTINGS: string = 'settings';
export const CARD_LINK_STUDY: string = 'study';
export const CARD_LINK_CONFIG: string = 'card-config';
