import { AppMessage, ConsolidationChain, UserProfile } from '../../model/Models';
import {
  NoticeSpec,
  appendMessage,
  dropNotice,
  pruneMessages as pruneMessageList,
  sortedMessages,
  upsertNotice as upsertNoticeEntry
} from '../MessageCenter';
import { spotDueCount, ungraduatedCount, needsBackupReminder } from '../../logic/Scheduler';
import { CONSOLIDATION_KIND, PROMPT_NONE, PROMPT_SECOND, chainRoundOf, chainsOf, consolidationKindOf,
  parseConsolidationKind, promptStateOf } from '../../logic/Consolidation';
import { StoreHost } from './StoreHost';

// 巩固提醒的标题：只有到点时才非空，消息中心与首页消息条共用一份，避免两处文案跑偏
function consolidationPromptTitle(chain: ConsolidationChain, now: number, zh: boolean): string {
  const promptState = promptStateOf(chain, now);
  if (promptState === PROMPT_NONE) {
    return '';
  }
  const round = chainRoundOf(chain);
  if (promptState === PROMPT_SECOND) {
    return zh ? `第${round}轮 · 第 2 次短时巩固` : `Round ${round} · second quick review`;
  }
  return zh ? `第${round}轮 · 该做短时巩固了` : `Round ${round} · quick review ready`;
}

function consolidationPromptBody(zh: boolean): string {
  return zh ? '把上一轮的卡片再练一遍，记忆会更牢。'
    : 'Go over the last round once more; it makes the words stick.';
}

// 应用内消息与持续提醒；统一异常上报也落在这里
export class MessageStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  private pruneMessages(now: number): boolean {
    return pruneMessageList(this.host.state, now);
  }

  // 只给当前学习者看自己的消息；userId 为空的（自动上报的异常）与账号无关，对谁都可见
  private visibleToActive(message: AppMessage): boolean {
    return message.userId.length === 0 || message.userId === this.host.state.activeUserId;
  }

  messagesIn24h(): AppMessage[] {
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
    let changed = this.pruneMessages(Date.now());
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
  // 归属当前学习者：提醒去重与清理都按人分
  logMessage(kind: string, title: string, body: string): void {
    const userId = this.host.state.activeUserId;
    if (appendMessage(this.host.state, kind, userId, title, body, Date.now())) {
      this.host.save();
    }
  }

  private upsertNotice(spec: NoticeSpec): boolean {
    return upsertNoticeEntry(this.host.state, spec, Date.now());
  }

  // 还没完成、且已经到点的短时巩固提醒文案。首页消息框靠它决定「要不要一直滚」：
  // 与是否已读无关，只看到期与完成
  pendingConsolidationTexts(): string[] {
    const now = Date.now();
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const user = this.activeUser();
    const list: string[] = [];
    if (!user) {
      return list;
    }
    for (const chain of chainsOf(this.host.state, user.id)) {
      const title = consolidationPromptTitle(chain, now, zh);
      if (title.length === 0) {
        continue;
      }
      list.push(`${title} · ${consolidationPromptBody(zh)}`);
    }
    return list;
  }

  private activeUser(): UserProfile | undefined {
    return this.host.state.users.find((c: UserProfile) => c.id === this.host.state.activeUserId);
  }

  // 到期复习和备份提醒是持续状态：有就保留一条，没有就移除
  syncNotices(): void {
    const now = Date.now();
    const zh = this.host.state.settings.uiLanguage === 'zh';
    let changed = this.pruneMessages(now);
    const user = this.activeUser();
    if (!user) {
      return;
    }
    const words = ungraduatedCount(this.host.state, user.id);
    const spots = spotDueCount(this.host.state, user.id, now);
    if (this.upsertNotice({
      kind: 'review',
      userId: user.id,
      active: words + spots > 0,
      title: zh ? '该复习了' : 'Time to review',
      body: zh ? `${words} 个词未毕业、${spots} 个词待抽查，点击开始复习。`
        : `${words} words in progress and ${spots} due for a check. Tap to review.`,
      doneTitle: zh ? '复习已完成' : 'Review done',
      doneBody: zh ? '当前没有待学习的词。' : 'Nothing is waiting right now.'
    })) {
      changed = true;
    }
    if (this.upsertNotice({
      kind: 'backup',
      userId: user.id,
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
      const title = consolidationPromptTitle(chain, now, zh);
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
        body: consolidationPromptBody(zh),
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

  // 统一异常入口：按模块给出可读文案，写入 24 小时去重的消息中心
  reportError(scope: string, code: string, detail: string): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    if (scope === 'db') {
      if (code === 'open' || code === 'load') {
        this.logMessage('error', zh ? '数据读取失败' : 'Load failed',
          zh ? '本地数据库读取失败，已尝试从本地文件恢复。'
            : 'Could not read the local database; trying the local file backup.');
        return;
      }
      this.logMessage('error', zh ? '数据保存失败' : 'Save failed',
        zh ? '数据库操作失败，已自动重试；持续失败时会临时保存到本地文件。'
          : 'Database operation failed. Retried automatically; falls back to a local file if it keeps failing.');
      return;
    }
    if (scope === 'media') {
      this.logMessage('error', zh ? '音频播放失败' : 'Audio failed',
        zh ? '音频服务异常，播放可能没有声音，请稍后重试。'
          : 'Media service error; audio may be silent. Please try again.');
      return;
    }
    if (scope === 'reminder') {
      this.logMessage('error', zh ? '提醒发布失败' : 'Reminder failed',
        zh ? '无法创建系统提醒，请在系统设置中检查通知权限。'
          : 'Could not schedule the reminder. Check notification permission in system settings.');
      return;
    }
    this.logMessage('error', `${scope} · ${code}`,
      zh ? `发生未知错误（${code}）：${detail}` : `Unexpected error (${code}): ${detail}`);
  }
}
