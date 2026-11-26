// 返回键策略：纯函数，不碰 ArkUI；Index 只负责按命令执行副作用
export enum BackKind {
  NONE = 'none',
  POP = 'pop',
  ROUTE = 'route',
  EXIT_MAIN = 'exit-main',
  CLOSE_CARD = 'close-card',
  LEAVE_STUDY = 'leave-study',
  LEAVE_WEAK = 'leave-weak',
  LEAVE_PRACTICE = 'leave-practice',
  SECTION_BACK = 'section-back'
}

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
  if (route === 'messages') {
    return command(BackKind.EXIT_MAIN, 'main', 1);
  }
  if (route === 'sound-practice') {
    // 音标练习只从卡片进入；卡片栈为空时退回主界面
    return ctx.cardDepth > 0 ? command(BackKind.POP, 'card') : command(BackKind.ROUTE, 'main');
  }
  if (route === 'card-demo') {
    return command(BackKind.POP, 'settings');
  }
  if (route === 'card') {
    return command(BackKind.CLOSE_CARD);
  }
  if (route === 'study') {
    return command(BackKind.LEAVE_STUDY);
  }
  if (route === 'weak-study') {
    return command(BackKind.LEAVE_WEAK);
  }
  if (route === 'practice') {
    return command(BackKind.LEAVE_PRACTICE);
  }
  if (route === 'user') {
    return command(BackKind.EXIT_MAIN, 'main', 1);
  }
  if (route === 'round-words') {
    return command(BackKind.EXIT_MAIN, 'main', 1);
  }
  if (route === 'favorites' || route === 'user-libraries') {
    return command(BackKind.POP, 'user');
  }
  if (route === 'library') {
    if (backTo === 'user' || backTo === 'user-libraries') {
      return command(BackKind.POP, backTo);
    }
    return command(BackKind.EXIT_MAIN, 'main', 1);
  }
  if (route === 'library-manage') {
    return command(BackKind.POP, 'settings');
  }
  if (route === 'unit') {
    return command(BackKind.POP, 'library');
  }
  if (route === 'dictionary') {
    return command(BackKind.POP, backTo.length > 0 ? backTo : 'main');
  }
  if (route === 'report') {
    return command(BackKind.POP, backTo.length > 0 ? backTo : 'settings');
  }
  if (route === 'settings') {
    // 二级页先收回列表，再退出设置
    return ctx.sectionOpen ? command(BackKind.SECTION_BACK) : command(BackKind.EXIT_MAIN, 'main', 1);
  }
  if (route === 'pin' || route === 'card-config') {
    return command(BackKind.EXIT_MAIN, 'main', 1);
  }
  return command(BackKind.NONE);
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
