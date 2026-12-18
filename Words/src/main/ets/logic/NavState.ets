// 返回键策略：纯函数，不碰 ArkUI；Index 只负责按命令执行副作用
import {
  ROUTE_CARD, ROUTE_CARD_CONFIG, ROUTE_CARD_DEMO, ROUTE_DICTIONARY, ROUTE_FAVORITES,
  ROUTE_LIBRARY, ROUTE_LIBRARY_MANAGE, ROUTE_MAIN, ROUTE_MESSAGES, ROUTE_PIN, ROUTE_PRACTICE,
  ROUTE_REPORT, ROUTE_REPORT_ISSUE, ROUTE_PRIVACY, ROUTE_ROUND_WORDS, ROUTE_SETTINGS, ROUTE_SOUND_PRACTICE, ROUTE_STUDY,
  ROUTE_UNIT, ROUTE_USER, ROUTE_USER_LIBRARIES, ROUTE_WEAK_STUDY, ROUTE_PHONETICS_GUIDE, ROUTE_PHONICS
} from './Routes';

export enum BackKind {
  NONE = 'none',
  POP = 'pop',
  ROUTE = 'route',
  EXIT_MAIN = 'exit-main',
  CLOSE_CARD = 'close-card',
  LEAVE_STUDY = 'leave-study',
  LEAVE_WEAK = 'leave-weak',
  LEAVE_PRACTICE = 'leave-practice',
  SECTION_BACK = 'section-back',
  SWITCH_TAB = 'switch-tab',
  CONFIRM_LEAVE = 'confirm-leave',
  LEAVE_APP = 'leave-app'
}

// 主界面双击返回：第一次只提示，窗口内再按一次才真正回桌面
export const EXIT_DOUBLE_PRESS_MS: number = 2000;

export interface BackContext {
  cardDepth: number;
  sectionOpen: boolean;
}

export interface BackCommand {
  kind: BackKind;
  route: string;
  tab: number;
}

function command(kind: BackKind, route: string = '', tab: number = -1): BackCommand {
  return { kind: kind, route: route, tab: tab };
}

export function resolveBack(route: string, backTo: string, ctx: BackContext): BackCommand {
  if (route === ROUTE_MESSAGES) {
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  if (route === ROUTE_SOUND_PRACTICE) {
    // 音标练习只从卡片进入；卡片栈为空时退回主界面
    return ctx.cardDepth > 0 ? command(BackKind.POP, ROUTE_CARD) : command(BackKind.ROUTE, ROUTE_MAIN);
  }
  if (route === ROUTE_PHONETICS_GUIDE) {
    // 易混音与常见问题从音标 tab 进入，返回时回到音标 tab
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 0);
  }
  if (route === ROUTE_PHONICS) {
    // 自然拼读同样挂在音标 tab 下，返回落回音标 tab
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 0);
  }
  if (route === ROUTE_CARD_DEMO) {
    return command(BackKind.POP, ROUTE_SETTINGS);
  }
  if (route === ROUTE_CARD) {
    return command(BackKind.CLOSE_CARD);
  }
  if (route === ROUTE_STUDY) {
    return command(BackKind.LEAVE_STUDY);
  }
  if (route === ROUTE_WEAK_STUDY) {
    return command(BackKind.LEAVE_WEAK);
  }
  if (route === ROUTE_PRACTICE) {
    return command(BackKind.LEAVE_PRACTICE);
  }
  if (route === ROUTE_USER) {
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  if (route === ROUTE_ROUND_WORDS) {
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  if (route === ROUTE_FAVORITES || route === ROUTE_USER_LIBRARIES) {
    return command(BackKind.POP, ROUTE_USER);
  }
  if (route === ROUTE_LIBRARY) {
    if (backTo === ROUTE_USER || backTo === ROUTE_USER_LIBRARIES) {
      return command(BackKind.POP, backTo);
    }
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  if (route === ROUTE_LIBRARY_MANAGE) {
    return command(BackKind.POP, ROUTE_SETTINGS);
  }
  if (route === ROUTE_UNIT) {
    return command(BackKind.POP, ROUTE_LIBRARY);
  }
  if (route === ROUTE_DICTIONARY) {
    return command(BackKind.POP, backTo.length > 0 ? backTo : ROUTE_MAIN);
  }
  if (route === ROUTE_REPORT) {
    return command(BackKind.POP, backTo.length > 0 ? backTo : ROUTE_SETTINGS);
  }
  if (route === ROUTE_REPORT_ISSUE) {
    // 举报与投诉从设置页进入，返回时弹回设置页
    return command(BackKind.POP, backTo.length > 0 ? backTo : ROUTE_SETTINGS);
  }
  if (route === ROUTE_PRIVACY) {
    // 隐私政策全文从设置的隐私分区进入，返回时退回设置页
    return command(BackKind.POP, backTo.length > 0 ? backTo : ROUTE_SETTINGS);
  }
  if (route === ROUTE_SETTINGS) {
    // 二级页先收回列表，再退出设置
    return ctx.sectionOpen ? command(BackKind.SECTION_BACK) : command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  if (route === ROUTE_PIN || route === ROUTE_CARD_CONFIG) {
    return command(BackKind.EXIT_MAIN, ROUTE_MAIN, 1);
  }
  return command(BackKind.NONE);
}

// 主界面（三个标签内）的返回：先回 Today，Today 上再连按两次才退出
export function resolveMainBack(tab: number, todayTab: number, lastPressedAt: number,
  now: number): BackCommand {
  if (tab !== todayTab) {
    return command(BackKind.SWITCH_TAB, ROUTE_MAIN, todayTab);
  }
  if (lastPressedAt > 0 && now - lastPressedAt <= EXIT_DOUBLE_PRESS_MS) {
    return command(BackKind.LEAVE_APP);
  }
  return command(BackKind.CONFIRM_LEAVE);
}

export interface NavEntry {
  route: string;
  backTo: string;
  tab: number;
}

// 页面栈：进入时记录回退目标，返回时连同上一页自身的回退目标一起还原
export class NavState {
  private stack: NavEntry[] = [];
  private entry: NavEntry = { route: 'boot', backTo: '', tab: -1 };

  route(): string {
    return this.entry.route;
  }

  backTo(): string {
    return this.entry.backTo;
  }

  tab(): number {
    return this.entry.tab;
  }

  depth(): number {
    return this.stack.length;
  }

  // 上一页；栈空返回 null
  backEntry(): NavEntry | null {
    return this.stack.length > 0 ? this.stack[this.stack.length - 1] : null;
  }

  // 进入新页面；同一路由换参数时不叠栈，避免返回键原地踏步
  enter(route: string, backTo: string = '', tab: number = -1): void {
    if (this.entry.route === route) {
      this.entry = { route: route, backTo: backTo, tab: tab };
      return;
    }
    this.stack.push(this.entry);
    this.entry = { route: route, backTo: backTo, tab: tab };
  }

  // 原地换页（不产生回退记录），如设置页进 PIN 解锁
  replace(route: string, backTo: string = '', tab: number = -1): void {
    this.entry = { route: route, backTo: backTo, tab: tab };
  }

  // 跟踪手动切换的 tab，返回时才能回到当初那个标签
  setTab(tab: number): void {
    this.entry.tab = tab;
  }

  // 回到主界面：清空回退链
  reset(route: string, tab: number = -1): void {
    this.stack = [];
    this.entry = { route: route, backTo: '', tab: tab };
  }

  pop(): boolean {
    if (this.stack.length === 0) {
      return false;
    }
    const prev = this.stack.pop();
    if (prev === undefined) {
      return false;
    }
    this.entry = prev;
    return true;
  }
}
