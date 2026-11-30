import { AppMessage, UserProfile } from '../../model/Models';
import {
  appendMessage,
  pruneMessages as pruneMessageList,
  sortedMessages,
  unreadCount,
  upsertNotice as upsertNoticeEntry
} from '../MessageCenter';
import { spotDueCount, ungraduatedCount, needsBackupReminder } from '../../logic/Scheduler';
import { PROMPT_FIRST, PROMPT_SECOND, chainRoundOf, chainsOf, consolidationKindOf, isConsolidationKind,
  promptStateOf } from '../../logic/Consolidation';
import { StoreHost } from './StoreHost';

// 应用内消息与持续提醒；统一异常上报也落在这里
export class MessageStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  private pruneMessages(now: number): boolean {
    return pruneMessageList(this.host.state, now);
  }

  messagesIn24h(): AppMessage[] {
    return sortedMessages(this.host.state, Date.now());
  }

  unreadMessageCount(): number {
    return unreadCount(this.host.state, Date.now());
  }

  markMessagesRead(): void {
    let changed = this.pruneMessages(Date.now());
    for (const message of this.host.state.messages) {
      if (!message.read) {
        message.read = true;
        changed = true;
      }
    }
    if (changed) {
      this.host.save();
    }
  }

  // 记录一条消息；只有 error 会按内容去重（见 MessageCenter.appendMessage）
  logMessage(kind: string, title: string, body: string): void {
    if (appendMessage(this.host.state, kind, title, body, Date.now())) {
      this.host.save();
    }
  }

  private upsertNotice(kind: string, active: boolean, title: string, body: string,
    doneTitle: string, doneBody: string, unreadWhenActivated: boolean = false,
    removeWhenResolved: boolean = false): boolean {
    return upsertNoticeEntry(this.host.state, kind, active, title, body, doneTitle, doneBody, Date.now(),
      unreadWhenActivated, removeWhenResolved);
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
    if (this.upsertNotice('review', words + spots > 0,
      zh ? '该复习了' : 'Time to review',
      zh ? `${words} 个词未毕业、${spots} 个词待抽查，点击开始复习。`
        : `${words} words in progress and ${spots} due for a check. Tap to review.`,
      zh ? '复习已完成' : 'Review done',
      zh ? '当前没有待学习的词。' : 'Nothing is waiting right now.')) {
      changed = true;
    }
    if (this.upsertNotice('backup', needsBackupReminder(this.host.state, now),
      zh ? '该备份了' : 'Backup reminder',
      zh ? '很久没有导出备份了，建议现在备份一次。'
        : 'No recent backup. Export one to keep your data safe.',
      zh ? '备份已完成' : 'Backup done',
      zh ? '最近已经导出过备份。' : 'A recent backup exists.')) {
      changed = true;
    }
    // 短时巩固取代了首页的提示条：到点就在这里留一条消息，点开直接开始巩固。
    // 每轮一条链、一条提醒：kind 带轮次，upsertNotice 按 kind 去重，多轮提醒可以并存。
    // 提醒不再按天/按时间失效：链还在一直提醒，用户什么时候看到都能练。
    const liveKinds: string[] = [];
    for (const chain of chainsOf(this.host.state, user.id)) {
      const promptState = promptStateOf(chain, now);
      if (promptState !== PROMPT_FIRST && promptState !== PROMPT_SECOND) {
        continue;
      }
      const round = chainRoundOf(chain);
      const kind = consolidationKindOf(round);
      liveKinds.push(kind);
      // 标题带轮次与第几次：提醒重新到期时文案会变，upsertNotice 才能把它重新标为未读
      const title = promptState === PROMPT_SECOND
        ? (zh ? `第${round}轮 · 第 2 次短时巩固` : `Round ${round} · second quick review`)
        : (zh ? `第${round}轮 · 该做短时巩固了` : `Round ${round} · quick review ready`);
      if (this.upsertNotice(kind, true, title,
        zh ? '把上一轮的卡片再练一遍，记忆会更牢。'
          : 'Go over the last round once more; it makes the words stick.',
        zh ? '短时巩固已完成' : 'Quick review done',
        zh ? '这一轮的短时巩固已经做完了。' : 'This round\'s quick review is done.', true, true)) {
        changed = true;
      }
    }
    // 链已完成或被裁掉的轮次，提醒行必须删掉，否则会留下点不动的僵尸行
    const staleKinds: string[] = [];
    for (const message of this.host.state.messages) {
      if (isConsolidationKind(message.kind) && !liveKinds.includes(message.kind) &&
        !staleKinds.includes(message.kind)) {
        staleKinds.push(message.kind);
      }
    }
    for (const kind of staleKinds) {
      if (this.upsertNotice(kind, false, '', '', '', '', true, true)) {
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
