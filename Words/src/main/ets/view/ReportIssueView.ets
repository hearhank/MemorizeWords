import { common } from '@kit.AbilityKit';
import { Palette } from '../common/Ui';
import { REPORT_EMAIL, ReportContent, buildReportContent, copyReportText, openReportMail } from '../service/ReportMail';

interface ReportTypeOption {
  key: string;
  en: string;
  zh: string;
}

// 举报类型：与参考页一致的四类，默认选中「未成年人权益」
const REPORT_TYPES: ReportTypeOption[] = [
  { key: 'minor', en: 'Minor rights and interests', zh: '未成年人权益' },
  { key: 'harmful', en: 'Inappropriate or harmful content', zh: '不适宜或有害内容' },
  { key: 'privacy', en: 'Personal information and privacy', zh: '个人信息与隐私' },
  { key: 'other', en: 'Other complaints', zh: '其他投诉' }
];

@Component
export struct ReportIssueView {
  onBack: () => void = () => {};
  onToast: (message: string) => void = () => {};
  t: (en: string, zh: string) => string = (en: string) => en;
  @State selectedKey: string = 'minor';
  @State detail: string = '';

  private typeLabel(option: ReportTypeOption): string {
    return this.t(option.en, option.zh);
  }

  private selectedOption(): ReportTypeOption {
    for (const option of REPORT_TYPES) {
      if (option.key === this.selectedKey) {
        return option;
      }
    }
    return REPORT_TYPES[0];
  }

  private currentContent(): ReportContent {
    return buildReportContent(this.typeLabel(this.selectedOption()), this.detail);
  }

  private async copyContent(text: string): Promise<void> {
    const ok = await copyReportText(text);
    this.onToast(ok
      ? this.t('Report content copied', '举报内容已复制')
      : this.t('Copy failed', '复制失败'));
  }

  // 打开邮件并举报：拉起失败（无邮件应用）时退化为复制内容，保证功能不崩
  private async openMail(): Promise<void> {
    const content = this.currentContent();
    let context: common.UIAbilityContext | undefined = undefined;
    try {
      const host = this.getUIContext().getHostContext();
      if (host !== undefined) {
        context = host as common.UIAbilityContext;
      }
    } catch (error) {
      context = undefined;
    }
    if (context === undefined) {
      await this.copyContent(content.plain);
      this.onToast(this.t('Could not open the email app. Report content copied instead.',
        '无法打开邮件应用，已改为复制举报内容。'));
      return;
    }
    const ok = await openReportMail(context, REPORT_EMAIL, content.subject, content.body);
    if (!ok) {
      await this.copyContent(content.plain);
      this.onToast(this.t('No email app is available. Report content copied — paste it into your email.',
        '未检测到可用的邮件应用，举报内容已复制，请粘贴到邮件中发送。'));
    }
  }

  private copyReport(): void {
    this.copyContent(this.currentContent().plain);
  }

  build() {
    Column() {
      // 顶栏：与项目其它全屏页一致的返回 + 标题
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Report an issue', '举报与投诉'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 16 }) {
          Text(this.t('If you find content or services in this app that may harm minors, describe it here. Parents or guardians may also report on a child\'s behalf.',
            '如发现本应用中的内容或服务可能侵害未成年人权益，请在这里说明情况。家长或监护人也可以代为举报。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(18)
            .width('100%')

          // 举报类型：卡片内一列可点选行，选中用主色实心圆 + 勾
          Column({ space: 10 }) {
            Text(this.t('Report type', '举报类型'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            Column({ space: 8 }) {
              ForEach(REPORT_TYPES, (option: ReportTypeOption) => {
                this.typeRow(option)
              }, (option: ReportTypeOption) => option.key)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          // 情况说明：多行文本框 + 敏感信息警示
          Column({ space: 10 }) {
            Text(this.t('Details', '情况说明'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            TextArea({
              text: this.detail,
              placeholder: this.t('Tell us the page, the problem and when it happened so we can investigate.',
                '请说明所在页面、问题内容和发生时间，方便我们核查。')
            })
              .width('100%')
              .height(140)
              .fontSize(13)
              .fontColor(Palette.ink)
              .backgroundColor(Palette.bg)
              .borderRadius(12)
              .padding(12)
              .onChange((value: string) => {
                this.detail = value;
              })
            Text(this.t('Do not include a child\'s name, school, ID number, password or payment credentials. If you attach a screenshot, mask personal information first.',
              '请勿填写儿童姓名、学校、身份证号码、密码或支付凭证。需要截图时，请先遮盖个人信息。'))
              .fontSize(11)
              .fontColor(Palette.danger)
              .lineHeight(16)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          // 两个操作按钮：主按钮打开邮件，次按钮复制内容
          Column({ space: 10 }) {
            Button(this.t('Open email and report', '打开邮件并举报'))
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.onPrimary)
              .backgroundColor(Palette.primary)
              .borderRadius(14)
              .onClick(() => {
                this.openMail();
              })
            Button(this.t('Copy report content', '复制举报内容'))
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.primary)
              .backgroundColor(Palette.primarySoft)
              .borderRadius(14)
              .onClick(() => {
                this.copyReport();
              })
          }
          .width('100%')

          // 受理邮箱
          Column({ space: 8 }) {
            Text(this.t('Report inbox', '举报受理邮箱'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            Text(REPORT_EMAIL)
              .fontSize(14)
              .fontColor(Palette.primary)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          // 处理说明与隐私承诺
          Column({ space: 8 }) {
            Text(this.t('After receiving your email, the developer will investigate and reply by email. You can also write to the same address to check progress.',
              '收到邮件后，开发者会及时核查、处理并通过邮件反馈；你也可以向同一邮箱查询处理进度。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')
            Text(this.t('Report content is only sent through the channel you choose when you copy it or send an email. Learning data, handwriting or diagnostics are never uploaded automatically.',
              '举报内容仅在你主动复制或发送邮件时交由所选渠道处理，不会自动上传学习数据、笔迹或诊断记录。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')
          }
          .width('100%')
        }
        .padding({ left: 20, right: 20, bottom: 28 })
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  typeRow(option: ReportTypeOption) {
    Row() {
      Text(this.typeLabel(option))
        .fontSize(14)
        .fontColor(Palette.ink)
        .layoutWeight(1)
      if (this.selectedKey === option.key) {
        Row() {
          Text('✓')
            .fontSize(12)
            .fontColor(Palette.onPrimary)
        }
        .width(20)
        .height(20)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Palette.primary)
        .borderRadius(10)
      } else {
        Row()
          .width(20)
          .height(20)
          .borderRadius(10)
          .border({ width: 1.5, color: Palette.line })
      }
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .onClick(() => {
      this.selectedKey = option.key;
    })
  }
}
