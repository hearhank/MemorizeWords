import { bundleManager } from '@kit.AbilityKit';
import { AppButton, Palette, SectionTitle } from '../common/Ui';

// 版本号取自打包信息，不在文案里手写，避免与 AppScope/app.json5 脱节
function readVersionText(): string {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return `${info.versionName} (${info.versionCode})`;
  } catch (error) {
    return '';
  }
}

// 关于页：纯展示 + 一条测试通知入口。
// 文案与逻辑从 SettingsView 整体搬过来，行为保持一致。
@Component
export struct SettingsAboutSection {
  @Prop section: string;
  onToast: (message: string) => void = () => {};
  onSendTestNotification: () => void = () => {};
  t: (en: string, zh: string) => string = (en: string) => en;
  private version: string = readVersionText();

  private shown(section: string): Visibility {
    return this.section === section ? Visibility.Visible : Visibility.None;
  }

  @Builder
  aboutLine(text: string) {
    Row({ space: 6 }) {
      Text('·')
        .fontSize(12)
        .fontColor(Palette.primary)
      Text(text)
        .fontSize(12)
        .fontColor(Palette.ink)
        .lineHeight(18)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column({ space: 16 }) {
      Column({ space: 10 }) {
        SectionTitle({ title: this.t('About', '关于') })
        Text(this.t('Memorize keeps words alive by making you recall them, not by letting you look at them.',
          'Memorize 用「反复取回」来记单词，重点不是看过，而是还能想起来。'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .lineHeight(18)
          .width('100%')

        if (this.version.length > 0) {
          Row({ space: 6 }) {
            Text(this.t('Version', '版本'))
              .fontSize(12)
              .fontColor(Palette.sub)
            Text(this.version)
              .fontSize(12)
              .fontColor(Palette.ink)
          }
          .width('100%')
        }

        this.aboutLine(this.t('Cards read themselves out: words, phrases, letters and phonemes. Turn this off under Card autoplay.',
          '卡片学习：单词、短语、字母、音标，打开即朗读；可在「卡片自动发声」里关掉。'))
        this.aboutLine(this.t('How a word graduates: every correct answer adds that type\'s points, a wrong one subtracts the same. 100 graduates it and starts a spot cycle from 0; inside the cycle 100 re-graduates it (+1 level), -100 drops one level. At level 0 it becomes an old word again; level 5 retires it.',
          '毕业机制：答对按该题型的分值加分、答错扣同样的分；累积到 100 毕业，并从 0 分开始抽查循环。循环内再满 100 算重新毕业（等级 +1），跌到 −100 降一级；等级减到 0 变回旧词，升到 5 级退役。'))
        this.aboutLine(this.t('After each round you do a short recall, then practice; graduated words join the normal pool and are spot-checked until they retire — each re-graduation starts a 7-day rest before the next check.',
          '练习与抽查：每轮学完先闭眼回想再练习；毕业词会像普通词一样进池，靠跨轮、跨天练习把分数练回 100。每次重新毕业休息 7 天，累计 3 次重新毕业后退役。'))
        this.aboutLine(this.t('Quick reviews: one 5 minutes after a round ends, another 30 minutes after you finish the first.',
          '短时巩固：每轮结束后 5 分钟提醒一次，首次巩固完成后再过 30 分钟提醒一次。'))
        this.aboutLine(this.t('Several learners can share one device, each with a separate local profile.',
          '多学习者：一台设备可建多个本地档案，进度互不干扰。'))
        this.aboutLine(this.t('Learning data stays on this device, and you can export a backup anytime. Only words missing from the built-in dictionary are looked up online.',
          '学习数据只存在本机，可随时导出备份；只有内置词典查不到的词才会联网查词。'))
      }
      .width('100%')

      Column({ space: 10 }) {
        SectionTitle({ title: this.t('Notification test', '消息测试') })
        Text(this.t('Tap and a system notification arrives in 5 seconds. Use it to check whether notifications and lock-screen display work on this phone.',
          '点一下，5 秒后发出一条系统通知。用来确认这台手机的通知权限与锁屏显示是否正常。'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .lineHeight(16)
          .width('100%')
        AppButton({
          label: this.t('Send a test notification', '发送测试通知'),
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => {
            this.onSendTestNotification();
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .visibility(this.shown('about'))
  }
}
