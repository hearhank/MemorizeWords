import { AppMessage, ConsolidationChain, UserProfile } from '../../model/Models';
import {
  NoticeSpec,
  appendMessage,
  dropNotice,
  pruneMessages as pruneMessageList,
  sortedMessages,
  upsertNotice as upsertNoticeEntry
} from '../MessageCenter';
import { needsBackupReminder, dayKeyOf } from '../../logic/Scheduler';
import { statusCountsOf } from '../../logic/TodayPool';
import { CONSOLIDATION_KIND, ConsolidationRef, ConsolidationStats, PROMPT_NONE, chainRoundOf, chainsOf,
  consolidationBody, consolidationKindOf, consolidationStatsOf, parseConsolidationKind, promptStateOf,
  promptTitleOf } from '../../logic/Consolidation';
import { StoreHost } from './StoreHost';

// 通知相关错误单独一种 kind：只有它点开应该去系统通知设置。
// 数据库/音频/未知错误是纯告知，不能把人往通知设置里送。
export const ERROR_KIND: string = 'error';
export const ERROR_NOTIFY_KIND: string = 'error-notify';
// 学习进度消息（「完成第 N 轮」）：消息页已移除，只留下清理入口
const PROGRESS_KIND: string = 'progress';

// 应用内消息与持续提醒；统一异常上报也落在这里
export class MessageStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  private pruneMessages(): boolean {
    return pruneMessageList(this.host.state);
  }

  // 只给当前学习者看自己的消息；userId 为空的（自动上报的异常）与账号无关，对谁都可见
  private visibleToActive(message: AppMessage): boolean {
    return message.userId.length === 0 || message.userId === this.host.state.activeUserId;
  }

  // 消息列表：不再按天清空，只留条数兑底（见 MessageCenter.MESSAGE_KEEP_LIMIT）
  todayMessages(): AppMessage[] {
    return sortedMessages(this.host.state, Date.now()).filter((message: AppMessage) =>
      this.visibleToActive(message));
  }

  unreadMessageCount(): number {
    const now = Date.now();
    let count = 0;
    for (const message of sortedMessages(this.host.state, now)) {
      if (!message.read && this.visibleToActive(message)) {
        count += 1;
      }
    }
    return count;
  }

  // 只看自己的：否则进一次消息中心会把另一个学习者的未读一并标读，首页提醒随之消失
  markMessagesRead(): void {
    let changed = this.pruneMessages();
    for (const message of this.host.state.messages) {
      if (!message.read && this.visibleToActive(message)) {
        message.read = true;
        changed = true;
      }
    }
    if (changed) {
      this.host.save();
    }
  }

  // 记录一条消息；只有 error 会按内容去重（见 MessageCenter.appendMessage）。
  // shared=true 表示与账号无关的系统信息（数据/音频/提醒服务异常），对所有学习者可见；
  // 其余是个人消息：归属当前学习者，提醒去重与清理都按人分
  logMessage(kind: string, title: string, body: string, shared: boolean = false): void {
    const userId = shared ? '' : this.host.state.activeUserId;
    if (appendMessage(this.host.state, kind, userId, title, body, Date.now())) {
      this.host.save();
    }
  }

  private upsertNotice(spec: NoticeSpec): boolean {
    return upsertNoticeEntry(this.host.state, spec, Date.now());
  }

  // 已到点、还没完成的巩固链，按最近轮次在前（chainsOf 已排好序）：
  // 首页消息框、消息页顶部统计都按这一个口径判断「还有几次没做」
  private dueChains(): ConsolidationChain[] {
    const user = this.activeUser();
    const list: ConsolidationChain[] = [];
    if (!user) {
      return list;
    }
    const now = Date.now();
    for (const chain of chainsOf(this.host.state, user.id)) {
      if (promptStateOf(chain, now) === PROMPT_NONE) {
        continue;
      }
      list.push(chain);
    }
    return list;
  }

  // 还没完成、且已经到点的短时巩固提醒文案。首页消息框靠它决定「要不要一直滚」：
  // 与是否已读无关，只看到期与完成
  pendingConsolidationTexts(): string[] {
    const now = Date.now();
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const list: string[] = [];
    for (const chain of this.dueChains()) {
      list.push(`${promptTitleOf(chain, now, zh)} · ${consolidationBody(zh)}`);
    }
    return list;
  }

  // 消息页顶部统计与「进入最近一次」按钮用：最近轮次在前，第一条即最近
  pendingConsolidationRefs(): ConsolidationRef[] {
    const list: ConsolidationRef[] = [];
    for (const chain of this.dueChains()) {
      list.push({ day: chain.day, round: chainRoundOf(chain) });
    }
    return list;
  }

  // 消息页顶部三数：完成 / 过期 / 待完成，三者互不重叠
  consolidationStats(): ConsolidationStats {
    const user = this.activeUser();
    if (!user) {
      return { done: 0, expired: 0, pending: 0 };
    }
    const now = Date.now();
    return consolidationStatsOf(this.host.state, user.id, dayKeyOf(now), now);
  }

  private activeUser(): UserProfile | undefined {
    return this.host.state.users.find((c: UserProfile) => c.id === this.host.state.activeUserId);
  }

  // 到期复习和备份提醒是持续状态：有就保留一条，没有就移除
  syncNotices(): void {
    const now = Date.now();
    const zh = this.host.state.settings.uiLanguage === 'zh';
    let changed = this.pruneMessages();
    const user = this.activeUser();
    if (!user) {
      return;
    }
    // 与首页/记录页同一口径：未毕业 = 今日池内未练 + 练过但未满 100 + 负分薄弱项
    // 三档互斥后薄弱项不再并入 todo/review，这里必须单独加上，否则提醒会漏掉负分词
    const counts = statusCountsOf(this.host.state, user.id, dayKeyOf(now));
    const words = counts.todo + counts.review + counts.weak;
    const pending = counts.todo;
    // 「完成第 N 轮」这类进度消息已从消息中心下线：清掉历史行，
    // 否则红点会为一条看不见的消息常亮
    if (dropNotice(this.host.state, PROGRESS_KIND, user.id)) {
      changed = true;
    }
    if (this.upsertNotice({
      kind: 'review',
      userId: user.id,
      active: words + pending > 0,
      title: zh ? '该复习了' : 'Time to review',
      body: zh ? `${words} 项未毕业，今天还有 ${pending} 项还没碰。`
        : `${words} items in progress, ${pending} not touched today.`,
      doneTitle: zh ? '复习已完成' : 'Review done',
      doneBody: zh ? '当前没有待学习的词。' : 'Nothing is waiting right now.'
    })) {
      changed = true;
    }
    if (this.upsertNotice({
      kind: 'backup',
      // 备份是整 APP 的、不分账号：所有人共用一条，读一次就算都看过
      userId: '',
      active: needsBackupReminder(this.host.state, now),
      title: zh ? '该备份了' : 'Backup reminder',
      body: zh ? '很久没有导出备份了，建议现在备份一次。'
        : 'No recent backup. Export one to keep your data safe.',
      doneTitle: zh ? '备份已完成' : 'Backup done',
      doneBody: zh ? '最近已经导出过备份。' : 'A recent backup exists.'
    })) {
      changed = true;
    }
    // 短时巩固取代了首页的提示条：到点就在这里留一条消息，点开直接开始巩固。
    // 每轮一条链、一条提醒：kind 带日期与轮次，同用户的提醒按 kind 去重，多轮并存。
    // 提醒不再按天/按时间失效：链还在一直提醒，用户什么时候看到都能练。
    const liveKinds: string[] = [];
    for (const chain of chainsOf(this.host.state, user.id)) {
      const title = promptTitleOf(chain, now, zh);
      if (title.length === 0) {
        continue;
      }
      const kind = consolidationKindOf(chain.day, chainRoundOf(chain));
      liveKinds.push(kind);
      if (this.upsertNotice({
        kind: kind,
        userId: user.id,
        active: true,
        title: title,
        body: consolidationBody(zh),
        doneTitle: zh ? '短时巩固已完成' : 'Quick review done',
        doneBody: zh ? '这一轮的短时巩固已经做完了。' : 'This round\'s quick review is done.',
        unreadWhenActivated: true,
        removeWhenResolved: true
      })) {
        changed = true;
      }
    }
    // 链已完成或被裁掉的轮次，提醒行必须删掉，否则会留下点不动的僵尸行。
    // 只看本用户的行：别的学习者的提醒不归这里管。
    const staleKinds: string[] = [];
    for (const message of this.host.state.messages) {
      if (message.userId !== user.id) {
        continue;
      }
      const legacy = message.kind === CONSOLIDATION_KIND;
      if (!legacy && parseConsolidationKind(message.kind) === undefined) {
        continue;
      }
      if (liveKinds.includes(message.kind) || staleKinds.includes(message.kind)) {
        continue;
      }
      staleKinds.push(message.kind);
    }
    for (const kind of staleKinds) {
      if (dropNotice(this.host.state, kind, user.id)) {
        changed = true;
      }
    }
    if (changed) {
      this.host.save();
    }
  }

  // 统一异常入口：按模块给出可读文案，写入 24 小时去重的消息中心。
  // 全部标为系统信息：数据库/音频/提醒服务出问题与「当时是谁在用」无关，
  // 不能只让当时在的那个学习者看到，也不能算到个人头上
  reportError(scope: string, code: string, detail: string): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    if (scope === 'db') {
      if (code === 'open' || code === 'load') {
        this.logMessage('error', zh ? '数据读取失败' : 'Load failed',
          zh ? '本地数据库读取失败，已尝试从本地文件恢复。'
            : 'Could not read the local database; trying the local file backup.', true);
        return;
      }
      this.logMessage('error', zh ? '数据保存失败' : 'Save failed',
        zh ? '数据库操作失败，已自动重试；持续失败时会临时保存到本地文件。'
          : 'Database operation failed. Retried automatically; falls back to a local file if it keeps failing.', true);
      return;
    }
    if (scope === 'media') {
      this.logMessage('error', zh ? '音频播放失败' : 'Audio failed',
        zh ? '音频服务异常，播放可能没有声音，请稍后重试。'
          : 'Media service error; audio may be silent. Please try again.', true);
      return;
    }
    if (scope === 'reminder') {
      this.logMessage(ERROR_NOTIFY_KIND, zh ? '提醒发布失败' : 'Reminder failed',
        zh ? '无法创建系统提醒，请在系统设置中检查通知权限。'
          : 'Could not schedule the reminder. Check notification permission in system settings.', true);
      return;
    }
    this.logMessage('error', `${scope} · ${code}`,
      zh ? `发生未知错误（${code}）：${detail}` : `Unexpected error (${code}): ${detail}`, true);
  }
}
