import { AppStore } from '../data/AppStore';
import { Grade, ItemKind, normWord, recallSecondsOf } from '../model/Models';
import { IpaSegment, canPlayPhoneme, ipaSegments, phonemeColorFor } from '../data/PhonemeData';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { common } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { TappableText } from '../common/TappableText';
import { cardTr } from '../common/I18n';
import { wordArtOf } from '../common/WordArt';
import { findEntry } from '../logic/Scheduler';

@Component
export struct StudyView {
  store: AppStore = AppStore.get();
  @State revealed: boolean = false;
  // 释义默认最多三行；只有点 more... 才展开并允许卡片变高
  @State meaningExpanded: boolean = false;
  // 音标打散：拉开间距并扩大每个音标的点击宽度
  @State ipaExpanded: boolean = false;
  @State meaningOverflow: boolean = false;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State finished: boolean = false;
  // 学完后先进入闭眼回想的倒计时，再提示进入练习
  @State recalling: boolean = false;
  @State recallLeft: number = 0;
  @State recallDone: boolean = false;
  @State empty: boolean = true;
  @State isWordCard: boolean = true;
  @State cardKey: string = '';
  @State cardWord: string = '';
  @State cardIpa: string = '';
  @State cardPos: string = '';
  @State cardMeaning: string = '';
  @State cardCounter: string = '';
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  // 学完最后一卡后自动进入练习，不再展示学习小结
  onDone: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};
  private timerId: number = -1;

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  // 单词配图：只有配了简笔画的单词才显示，音标卡不显示
  private art(): Resource | undefined {
    if (!this.isWordCard) {
      return undefined;
    }
    return wordArtOf(normWord(this.cardWord.length > 0 ? this.cardWord : this.cardKey));
  }

  // 变形词与原形的关系（如 plural of study）；不是变形词时为空
  private formLabel(): string {
    if (!this.isWordCard || this.cardWord.length === 0) {
      return '';
    }
    const entry = findEntry(this.store.state, normWord(this.cardWord));
    if (!entry || entry.formOf === undefined) {
      return '';
    }
    const en = entry.formEn === undefined ? '' : entry.formEn;
    const zh = entry.formZh === undefined ? '' : entry.formZh;
    return this.t(en, zh);
  }

  private formBase(): string {
    const entry = findEntry(this.store.state, normWord(this.cardWord));
    return entry && entry.formOf !== undefined ? entry.formOf : '';
  }

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.syncFromStore();
    this.speakCard();
  }

  aboutToDisappear(): void {
    this.stopTimer();
  }

  // 单词卡读单词，音标卡播放音标录音
  private speakCard(): void {
    if (this.empty || this.finished) {
      return;
    }
    if (this.isWordCard) {
      TtsService.get().speak(this.cardWord);
      return;
    }
    if (!canPlayPhoneme(this.cardKey)) {
      return;
    }
    PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.cardKey);
  }

  // 没有录音的音标或播放中，Listen 置灰
  private canListen(): boolean {
    return (this.isWordCard || canPlayPhoneme(this.cardKey)) && !this.audioBusy;
  }

  // 判断释义是否超过三行，超过才显示 more...
  private refreshMeaningOverflow(): void {
    if (this.cardMeaning.length === 0) {
      this.meaningOverflow = false;
      return;
    }
    let screenVp = 360;
    try {
      screenVp = this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
    } catch (err) {
      screenVp = 360;
    }
    // 页面左右各 20vp，卡片左右各 22vp
    const widthVp = Math.max(120, screenVp - 84);
    const full = this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: this.cardMeaning,
      fontSize: 20,
      lineHeight: 28,
      constraintWidth: widthVp
    });
    const clipped = this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: this.cardMeaning,
      fontSize: 20,
      lineHeight: 28,
      constraintWidth: widthVp,
      maxLines: 3
    });
    const fullHeight = full.height === undefined ? 0 : parseFloat(String(full.height));
    const clippedHeight = clipped.height === undefined ? 0 : parseFloat(String(clipped.height));
    if (!Number.isFinite(fullHeight) || !Number.isFinite(clippedHeight) ||
      fullHeight <= 0 || clippedHeight <= 0) {
      // 测量不可用时退化为字符数判断
      this.meaningOverflow = this.cardMeaning.length > 70;
      return;
    }
    this.meaningOverflow = fullHeight > clippedHeight + 0.5;
  }

  private syncFromStore(): void {
    this.meaningExpanded = false;
    this.meaningOverflow = false;
    this.ipaExpanded = false;
    const session = this.store.session;
    if (!session) {
      this.finished = true;
      this.empty = true;
      this.cardCounter = '0 / 0';
      return;
    }
    this.cardCounter = `${session.index + 1} / ${session.cards.length}`;
    if (session.index >= session.cards.length) {
      this.finished = true;
      this.empty = true;
      return;
    }
    this.finished = false;
    this.empty = false;
    const card = session.cards[session.index];
    this.revealed = session.revealed;
    this.isWordCard = card.kind === ItemKind.WORD;
    this.cardKey = card.key;
    this.cardWord = card.word;
    this.cardIpa = card.ipa;
    this.cardPos = card.pos;
    this.cardMeaning = card.meaning;
    this.refreshMeaningOverflow();
  }

  private reveal(): void {
    this.store.revealCard();
    this.revealed = true;
    this.onChange();
  }

  // 不再自评：前进一张即默认按 Good 推进记忆曲线
  private async advance(): Promise<void> {
    // 正在朗读时不响应下一步和滑动切卡
    if (this.empty || this.recalling || this.audioBusy) {
      return;
    }
    const session = this.store.session;
    // 弱项学习、到期复习与卡片示例不做闭眼回想，直接进入练习
    const skipRecall = session !== null &&
      (session.mode === 'weak' || session.mode === 'review' || session.mode === 'demo');
    const done = await this.store.gradeStudy(Grade.GOOD);
    this.onChange();
    if (!done) {
      this.syncFromStore();
      if (!this.empty) {
        this.speakCard();
      }
      return;
    }
    this.store.clearSession();
    if (skipRecall) {
      this.onDone();
      return;
    }
    this.beginRecall();
  }

  private beginRecall(): void {
    const user = this.store.activeUser();
    const seconds = recallSecondsOf(user);
    // 0 秒表示不做闭眼回想，学完直接进入练习
    if (seconds <= 0) {
      this.onDone();
      return;
    }
    this.recallLeft = seconds;
    this.recallDone = false;
    this.recalling = true;
    this.startTimer();
  }

  private startTimer(): void {
    this.stopTimer();
    this.timerId = setInterval(() => {
      if (this.recallLeft <= 1) {
        this.recallLeft = 0;
        this.recallDone = true;
        this.stopTimer();
        return;
      }
      this.recallLeft -= 1;
    }, 1000);
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private finish(): void {
    this.store.clearSession();
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.recalling) {
        this.recallView()
      } else if (this.finished) {
        this.emptyView()
      } else {
        this.studyView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  studyView() {
    Column({ space: 14 }) {
      Row() {
        Text(this.t('Study', '学习'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(this.cardCounter)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text(this.t('  Close', '  关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => {
            this.store.clearSession();
            this.onChange();
            this.onExit();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      if (!this.empty) {
        Scroll() {
          Column({ space: 16 }) {
            Column({ space: 12 }) {
              // 顶部一行：左侧词性标签，右侧喇叭，和单词卡片保持一致
              Row() {
                if (this.cardPos.length > 0) {
                  // 非交互标签：用中性灰底小字，和右侧可点击的蓝色按钮区分
                  Text(this.cardPos)
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.sub)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.chipBg)
                    .borderRadius(6)
                }
                Blank()
                SpeakerButton({
                  canPlay: this.canListen(),
                  onTap: () => this.speakCard()
                })
              }
              .width('100%')

              // 所有卡片都保留图片位：有配图显示简笔画，没有配图留空，切卡时不跳动
              Column({ space: 2 }) {
                Row() {
                  if (this.art() !== undefined) {
                    Image(this.art() as Resource)
                      .width(72)
                      .height(72)
                      .objectFit(ImageFit.Contain)
                      .draggable(false)
                  }
                }
                .width('100%')
                .height(72)
                .margin({ top: -6, bottom: -6 })
                .justifyContent(FlexAlign.Center)

                // 单词和音标的字形高度不同，标题行按最高字形固定高度
                Row() {
                  Text(this.cardWord)
                    .fontSize(42)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(Palette.ink)
                    .height(60)
                    .lineHeight(60)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '100%' })
                    .decoration(this.isWordCard ? { type: TextDecorationType.None } :
                      { type: TextDecorationType.Underline, color: Palette.primary })
                    .onClick(() => {
                      if (!this.isWordCard) {
                        this.onOpenPhoneme(this.cardKey);
                      }
                    })
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
              }
              .width('100%')

              // 音标卡没有音标行，固定占位，保证和单词卡的高度、位置一致
              if (this.cardIpa.length > 0) {
                Row({ space: 8 }) {
                  if (!this.ipaExpanded) {
                    Text() {
                      ForEach(this.segments(), (segment: IpaSegment, index: number) => {
                        if (segment.symbol.length > 0) {
                          Span(segment.text)
                            .fontColor(phonemeColorFor(segment.symbol))
                            .decoration({ type: TextDecorationType.Underline, color: phonemeColorFor(segment.symbol) })
                            .onClick(() => this.onOpenPhoneme(segment.symbol))
                        } else {
                          Span(segment.text)
                            .fontColor(Palette.sub)
                        }
                      }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
                    }
                    .fontSize(20)
                    .textAlign(TextAlign.Center)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  } else {
                    // 打散：拉开音标间距，并给每个音标左右留白，点击宽度约翻倍
                    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center,
                      alignItems: ItemAlign.Baseline }) {
                      ForEach(this.segments(), (segment: IpaSegment, index: number) => {
                        if (segment.symbol.length > 0) {
                          Text(segment.text)
                            .fontSize(20)
                            .fontColor(phonemeColorFor(segment.symbol))
                            .decoration({ type: TextDecorationType.Underline, color: phonemeColorFor(segment.symbol) })
                            .padding({ left: 8, right: 8 })
                            .margin({ left: 2, right: 2 })
                            .onClick(() => this.onOpenPhoneme(segment.symbol))
                        } else {
                          Text(segment.text)
                            .fontSize(20)
                            .fontColor(Palette.sub)
                            .margin({ left: 2, right: 2 })
                        }
                      }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
                    }
                    .layoutWeight(1)
                  }

                  Text(this.ipaExpanded ? this.t('Merge', '合并') : this.t('Split', '拆开'))
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.primary)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(8)
                    .onClick(() => {
                      this.ipaExpanded = !this.ipaExpanded;
                    })
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .constraintSize({ minHeight: 28 })
              } else {
                Stack() {
                }
                .width('100%')
                .height(28)
              }

              // 变形词（studies 等）标注与原形的关系，点击打开原形卡片
              if (this.formLabel().length > 0) {
                Text(this.formLabel())
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .onClick(() => this.onOpenWord(this.formBase()))
              }

              Divider().color(Palette.line)

              // 未揭示提示和揭示后的释义共用固定高度；只有点 more... 才允许卡片变高
              Column({ space: 6 }) {
                if (this.revealed) {
                  Text(this.t('Meaning', '释义'))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                  // 释义始终可点词跳转；未展开时最多三行，超出显示 more...
                  Column() {
                    TappableText({
                      text: this.cardMeaning,
                      fontSize: 20,
                      onWord: (word: string) => this.onOpenWord(word)
                    })
                  }
                  .width('100%')
                  .constraintSize({ maxHeight: this.meaningExpanded ? 10000 : 90 })
                  .clip(true)

                  if (this.meaningExpanded) {
                    Text(this.t('Underlined words open their own card.', '带下划线的单词可以打开独立卡片。'))
                      .fontSize(11)
                      .fontColor(Palette.sub)
                      .width('100%')
                  } else {
                    Text(this.t('more...', '更多...'))
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .width('100%')
                      .textAlign(TextAlign.End)
                      .visibility(this.meaningOverflow ? Visibility.Visible : Visibility.Hidden)
                      .onClick(() => {
                        this.meaningExpanded = true;
                      })
                  }
                } else {
                  Text(this.t('Tap to reveal the meaning', '点击显示释义'))
                    .fontSize(14)
                    .fontColor(Palette.sub)
                  Text(this.t('Try to remember before you look.', '看答案前先回忆一下。'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
              }
              .width('100%')
              .justifyContent(this.revealed ? FlexAlign.Start : FlexAlign.Center)
              .constraintSize({
                minHeight: 140,
                maxHeight: this.revealed && this.meaningExpanded ? 10000 : 140
              })
              .padding({ top: 4, bottom: 4 })
              .onClick(() => {
                if (!this.revealed) {
                  this.reveal();
                }
              })
            }
            .width('100%')
            .padding(22)
            .backgroundColor(Palette.surface)
            .borderRadius(22)
            .gesture(
              SwipeGesture({ direction: SwipeDirection.Horizontal })
                .onAction(() => this.advance())
            )

            AppButton({
              label: this.t('Next', '下一步'),
              isEnabled: !this.audioBusy,
              onTap: () => this.advance()
            })

            Text(this.t('Tap Next or swipe the card to continue.', '点“下一步”或滑动卡片继续。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ bottom: 24 })
          }
          .padding({ left: 20, right: 20, top: 10 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  // 闭眼回想倒计时：结束后提示进入练习
  @Builder
  recallView() {
    Column({ space: 18 }) {
      Row() {
        Blank()
        Text(this.t('Close', '关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.finish())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12 })

      Blank()
      Text(this.t('Close your eyes', '闭上眼睛'))
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
        .textAlign(TextAlign.Center)
      Text(this.t('Recall what you just learned in this round.', '回忆这一轮刚学过的内容。'))
        .fontSize(14)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .lineHeight(22)
        .padding({ left: 32, right: 32 })

      Text(`${this.recallLeft}`)
        .fontSize(92)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.recallDone ? Palette.success : Palette.primary)

      if (this.recallDone) {
        Text(this.t('Time is up. Ready for practice?', '时间到，准备练习了吗？'))
          .fontSize(16)
          .fontColor(Palette.ink)
          .textAlign(TextAlign.Center)
      } else {
        Text(this.t('Stay calm and go over the cards in your mind.', '放轻松，在脑海里过一遍卡片。'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }
      Blank()

      if (this.recallDone) {
        AppButton({
          label: this.t('Start practice', '开始练习'),
          onTap: () => this.onDone()
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, bottom: 24 })
  }

  @Builder
  emptyView() {
    Column({ space: 14 }) {
      Blank()
      Text(this.t('No cards for this round', '本轮没有卡片'))
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      Blank()
      AppButton({ label: this.t('Close', '关闭'), onTap: () => this.finish() })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, bottom: 24 })
  }

  private segments(): IpaSegment[] {
    return ipaSegments(this.cardIpa);
  }
}
