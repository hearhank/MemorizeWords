import { UserProfile, disabledQuizTypesOf, todayKey } from '../../model/Models';
import { buildCardSnapshot, buildCardSnapshotFor } from '../../logic/CardData';
import { dailySettings, effectiveSettings } from '../../logic/Scheduler';
import { CardService } from '../../service/CardService';
import { StoreHost } from './StoreHost';

// 桌面卡片：快照推送、绑定用户、推送配置变化判断
export class CardStore {
  private host: StoreHost;
  private publishedMaxRounds: number = -1;
  private publishedAccent: string = '';
  private publishedLanguage: string = '';
  private publishedNewWords: number = -2;
  private publishedPhonemeEnabled: boolean = false;
  private publishedPhonemesPerDay: number = -2;
  private publishedDisabledTypes: string = '';
  private cardDirty: boolean = false;
  private publishedCardDay: string = '';

  constructor(host: StoreHost) {
    this.host = host;
  }

  private activeUser(): UserProfile | undefined {
    return this.host.state.users.find((c: UserProfile) => c.id === this.host.state.activeUserId);
  }

  // 把当前进度同步给桌面卡片；每张卡按绑定用户取快照，未绑定时跟随当前用户
  publishCard(): void {
    const context = this.host.context;
    if (context === null) {
      return;
    }
    try {
      const now = Date.now();
      const activeSnapshot = buildCardSnapshot(this.host.state, now);
      this.rememberPublishedConfig();
      CardService.writeActiveSnapshot(context, activeSnapshot);
      const ids = CardService.formIds(context);
      if (ids.length > 0) {
        const bindings = CardService.bindings(context);
        for (const formId of ids) {
          const bound = bindings[formId] ? bindings[formId] : '';
          const valid = bound.length > 0 &&
            this.host.state.users.some((c: UserProfile) => c.id === bound);
          const userId = valid ? bound : this.host.state.activeUserId;
          const snapshot = userId === this.host.state.activeUserId
            ? activeSnapshot
            : buildCardSnapshotFor(this.host.state, userId, now);
          CardService.pushForm(context, formId, snapshot);
        }
      }
      this.cardDirty = false;
      this.publishedCardDay = todayKey();
    } catch (error) {
    }
  }

  // 卡片设置页：读取与保存某张卡绑定的用户，空字符串表示跟随当前用户
  cardUserFor(formId: string): string {
    const context = this.host.context;
    return context === null ? '' : CardService.userForForm(context, formId);
  }

  private rememberPublishedConfig(): void {
    const user = this.activeUser();
    if (!user) {
      this.publishedMaxRounds = -1;
      this.publishedAccent = '';
      this.publishedLanguage = this.host.state.settings.uiLanguage;
      this.publishedNewWords = -2;
      this.publishedPhonemeEnabled = false;
      this.publishedPhonemesPerDay = -2;
      this.publishedDisabledTypes = '';
      return;
    }
    const config = effectiveSettings(this.host.state, user.id);
    const daily = dailySettings(this.host.state, user.id);
    this.publishedMaxRounds = daily.maxSessionsPerDay;
    this.publishedAccent = config.ipaAccent;
    this.publishedLanguage = config.uiLanguage;
    this.publishedNewWords = daily.newWordsPerDay;
    this.publishedPhonemeEnabled = daily.phonemeEnabled;
    this.publishedPhonemesPerDay = daily.phonemesPerDay;
    // 隐藏题型按用户存：卡片展示的是这个学习者，判断口径也跟着他走（未设置时回退设备级默认）
    this.publishedDisabledTypes = disabledQuizTypesOf(this.host.state, user.id).join(',');
  }

  // 只有影响卡片内容的设置变化才需要推送
  cardConfigChanged(): boolean {
    const user = this.activeUser();
    if (!user) {
      return this.host.state.settings.uiLanguage !== this.publishedLanguage;
    }
    const config = effectiveSettings(this.host.state, user.id);
    const daily = dailySettings(this.host.state, user.id);
    return daily.maxSessionsPerDay !== this.publishedMaxRounds ||
      config.ipaAccent !== this.publishedAccent ||
      config.uiLanguage !== this.publishedLanguage ||
      daily.newWordsPerDay !== this.publishedNewWords ||
      daily.phonemeEnabled !== this.publishedPhonemeEnabled ||
      daily.phonemesPerDay !== this.publishedPhonemesPerDay ||
      disabledQuizTypesOf(this.host.state, user.id).join(',') !== this.publishedDisabledTypes;
  }

  async bindCardUser(formId: string, userId: string): Promise<void> {
    const context = this.host.context;
    if (context === null || formId.length === 0) {
      return;
    }
    CardService.bindFormUser(context, formId, userId);
    this.publishCard();
  }

  markCardDirty(): void {
    this.cardDirty = true;
  }

  // 退后台/跨零点时需要重新推送卡片
  needsPush(): boolean {
    return this.cardDirty || this.publishedCardDay !== todayKey();
  }
}
