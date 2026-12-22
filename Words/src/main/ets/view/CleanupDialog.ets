import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 清理数据的统一入口：三档按需勾选，清空全部要额外输入确认
@CustomDialog
export struct CleanupDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  // 当前学习者名字，用于「重置该用户的学习进度」这一项的说明
  learnerName: string = '';
  onConfirm: (today: boolean, userProgress: boolean, all: boolean) => void = () => {};
  onClosed: () => void = () => {};

  @State today: boolean = false;
  @State userProgress: boolean = false;
  @State all: boolean = false;
  @State confirmText: string = '';
  @State error: string = '';

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private allConfirmed(): boolean {
    return this.confirmText.trim().toUpperCase() === 'DELETE';
  }

  private canConfirm(): boolean {
    if (!this.today && !this.userProgress && !this.all) {
      return false;
    }
    return !this.all || this.allConfirmed();
  }

  private confirm(): void {
    if (!this.canConfirm()) {
      this.error = this.all
        ? this.t('Type DELETE to confirm', '请输入 DELETE 确认')
        : this.t('Choose at least one item', '至少选择一项');
      return;
    }
    this.error = '';
    this.onConfirm(this.today, this.userProgress, this.all);
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.t('Clear data', '清理数据'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('✕')
          .fontSize(16)
          .fontColor(Palette.sub)
          .padding(6)
          .onClick(() => this.onClosed())
      }
      .width('100%')

      CleanupOptionRow({
        title: this.t("Today's plan", '当日学习计划'),
        desc: this.t('Clears today\'s ungraduated progress, rounds and records, then rebuilds today\'s pool. Graduated words are kept.',
          '清零当天未毕业词的学习状态，还原当天轮次与记录，再按条件重新拉取词组。毕业词不受影响。'),
        checked: this.today,
        onTap: () => {
          this.today = !this.today;
          this.error = '';
        }
      })

      CleanupOptionRow({
        title: this.t(`${this.learnerName.length > 0 ? this.learnerName : 'This learner'}'s progress`,
          `${this.learnerName.length > 0 ? this.learnerName : '当前学习者'}的学习进度`),
        desc: this.t('Clears this learner\'s progress and keeps other accounts.',
          '清空这位学习者的全部学习进度，其它账号不受影响。'),
        checked: this.userProgress,
        onTap: () => {
          this.userProgress = !this.userProgress;
          this.error = '';
        }
      })

      CleanupOptionRow({
        title: this.t('Everything', '清空全部数据'),
        desc: this.t('Removes all learners, libraries, progress and settings. This cannot be undone.',
          '删除全部学习者、词库、进度与设置，无法恢复。'),
        checked: this.all,
        danger: true,
        onTap: () => {
          this.all = !this.all;
          this.confirmText = '';
          this.error = '';
        }
      })

      if (this.all) {
        Text(this.t('Type DELETE to confirm', '输入 DELETE 确认清空全部'))
          .fontSize(11)
          .fontColor(Palette.danger)
          .width('100%')
        TextInput({ placeholder: 'DELETE', text: this.confirmText })
          .constraintSize({ minHeight: 40 })
          .borderRadius(10)
          .backgroundColor(Palette.surface)
          .onChange((value: string) => {
            this.confirmText = value;
            this.error = '';
          })
      }

      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(11)
          .fontColor(Palette.danger)
          .width('100%')
      }

      AppButton({
        label: this.t('Clear selected', '清理所选'),
        bg: this.all ? Palette.danger : Palette.primary,
        isEnabled: this.canConfirm(),
        onTap: () => this.confirm()
      })
      AppButton({
        label: this.t('Cancel', '取消'),
        bg: Palette.chipBg,
        fg: Palette.sub,
        onTap: () => this.onClosed()
      })
    }
    .width('94%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }
}

// 选项行单独成组件：@Builder 按值传参时状态变化不会刷新内部 UI，
// 勾选符号与颜色会停在首次渲染，表现为「点了没打勾」
@Component
struct CleanupOptionRow {
  title: string = '';
  desc: string = '';
  danger: boolean = false;
  onTap: () => void = () => {};
  @Prop checked: boolean = false;

  build() {
    Row({ space: 10 }) {
      Text(this.checked ? '☑' : '☐')
        .fontSize(18)
        .fontColor(this.checked ? (this.danger ? Palette.danger : Palette.primary) : Palette.sub)
      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(14)
          .fontColor(this.danger ? Palette.danger : Palette.ink)
        Text(this.desc)
          .fontSize(11)
          .fontColor(Palette.sub)
          .lineHeight(15)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10, left: 12, right: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
    .onClick(() => this.onTap())
  }
}
