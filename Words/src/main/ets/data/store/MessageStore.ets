import { AppMessage, ChildProfile } from '../../model/Models';
import {
  appendMessage,
  pruneMessages as pruneMessageList,
  sortedMessages,
  unreadCount,
  upsertNotice as upsertNoticeEntry
} from '../MessageCenter';
import { duePhonemeSymbols, needsBackupReminder, reviewWordTotal } from '../../logic/Scheduler';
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

  // 记录一条消息；同样内容在 24 小时内不重复添加
  logMessage(kind: string, title: string, body: string): void {
    if (appendMessage(this.host.state, kind, title, body, Date.now())) {
      this.host.save();
    }
  }

  private upsertNotice(kind: string, active: boolean, title: string, body: string,
    doneTitle: string, doneBody: string): boolean {
    return upsertNoticeEntry(this.host.state, kind, active, title, body, doneTitle, doneBody, Date.now());
  }

  private activeChild(): ChildProfile | undefined {
    return this.host.state.children.find((c: ChildProfile) => c.id === this.host.state.activeChildId);
  }

  // 到期复习和备份提醒是持续状态：有就保留一条，没有就移除
  syncNotices(): void {
    const now = Date.now();
    const zh = this.host.state.settings.uiLanguage === 'zh';
    let changed = this.pruneMessages(now);
    const child = this.activeChild();
    if (!child) {
      return;
    }
    const words = reviewWordTotal(this.host.state, child.id, now);
    const sounds = duePhonemeSymbols(this.host.state, child.id, now).length;
    if (this.upsertNotice('review', words + sounds > 0,
      zh ? '该复习了' : 'Time to review',
      zh ? `${words} 个单词、${sounds} 个音标已到期，点击开始复习。`
        : `${words} words and ${sounds} sounds are due. Tap to review.`,
      zh ? '复习已完成' : 'Review done',
      zh ? '当前没有到期的单词或音标。' : 'Nothing is due right now.')) {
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
