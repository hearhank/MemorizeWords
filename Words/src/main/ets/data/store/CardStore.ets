import { ChildProfile, todayKey } from '../../model/Models';
import { buildCardSnapshot, buildCardSnapshotFor } from '../../logic/CardData';
import { effectiveSettings } from '../../logic/Scheduler';
import { CardService } from '../../service/CardService';
import { StoreHost } from './StoreHost';

// 桌面卡片：快照推送、绑定孩子、推送配置变化判断
export class CardStore {
  private host: StoreHost;
  private publishedMaxRounds: number = -1;
  private publishedAccent: string = '';
  private publishedLanguage: string = '';
  private cardDirty: boolean = false;
  private publishedCardDay: string = '';

  constructor(host: StoreHost) {
    this.host = host;
  }

  private activeChild(): ChildProfile | undefined {
    return this.host.state.children.find((c: ChildProfile) => c.id === this.host.state.activeChildId);
  }

  // 把当前进度同步给桌面卡片；每张卡按绑定孩子取快照，未绑定时跟随当前孩子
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
            this.host.state.children.some((c: ChildProfile) => c.id === bound);
          const childId = valid ? bound : this.host.state.activeChildId;
          const snapshot = childId === this.host.state.activeChildId
            ? activeSnapshot
            : buildCardSnapshotFor(this.host.state, childId, now);
          CardService.pushForm(context, formId, snapshot);
        }
      }
      this.cardDirty = false;
      this.publishedCardDay = todayKey();
    } catch (error) {
    }
  }

  // 卡片设置页：读取与保存某张卡绑定的孩子，空字符串表示跟随当前孩子
  cardChildFor(formId: string): string {
    const context = this.host.context;
    return context === null ? '' : CardService.childForForm(context, formId);
  }

  private rememberPublishedConfig(): void {
    const child = this.activeChild();
    if (!child) {
      this.publishedMaxRounds = -1;
      this.publishedAccent = '';
      this.publishedLanguage = this.host.state.settings.uiLanguage;
      return;
    }
    const config = effectiveSettings(this.host.state, child.id);
    this.publishedMaxRounds = config.maxSessionsPerDay;
    this.publishedAccent = config.ipaAccent;
    this.publishedLanguage = config.uiLanguage;
  }

  // 只有影响卡片内容的设置变化才需要推送
  cardConfigChanged(): boolean {
    const child = this.activeChild();
    if (!child) {
      return this.host.state.settings.uiLanguage !== this.publishedLanguage;
    }
    const config = effectiveSettings(this.host.state, child.id);
    return config.maxSessionsPerDay !== this.publishedMaxRounds ||
      config.ipaAccent !== this.publishedAccent ||
      config.uiLanguage !== this.publishedLanguage;
  }

  async bindCardChild(formId: string, childId: string): Promise<void> {
    const context = this.host.context;
    if (context === null || formId.length === 0) {
      return;
    }
    CardService.bindFormChild(context, formId, childId);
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
