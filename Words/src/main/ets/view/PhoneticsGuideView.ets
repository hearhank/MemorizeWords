import { AppStore } from '../data/AppStore';
import { GuideFaq, MINIMAL_PAIRS, MinimalPair, PairWord, PHONETICS_FAQ } from '../data/PhoneticsGuide';
import {
  displayIpa, displayPhoneme, displayUsIpa, phonemeTypeBgFor, phonemeTypeColorFor, phonemeUkText
} from '../data/PhonemeData';
import { normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { AudioFacade } from '../service/AudioFacade';
import { wordAudioFile } from '../data/WordAudioFiles';
import { Palette } from '../common/Ui';
import { isChinese, tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';

// 易混音对比 + 国际音标常见问题：从音标 tab 下面的入口进入
@Component
export struct PhoneticsGuideView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  // 一次只展开一条，避免长答案把整页撑开
  @State openIndex: number = -1;

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private lang(en: string, zh: string): string {
    return isChinese(this.store) ? zh : en;
  }

  // 例词音标跟当前口音走。美式字段的裸 i / 裸 e 要借英式字段展开（sheep 写作 /ʃip/），
  // 直接走 displayIpa 会被归一成 /ʃɪp/，和 ship 撞成一样
  private ipaOf(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    if (entry === undefined) {
      return '';
    }
    if (this.store.settings().ipaAccent === 'us' && entry.ipaUs.length > 0) {
      return displayUsIpa(entry.ipaUs, entry.ipa);
    }
    return displayIpa(entry.ipa);
  }

  private playSymbol(symbol: string): void {
    AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, symbol);
  }

  private speakWord(word: string): void {
    if (this.audioBusy) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.Context;
    const file = wordAudioFile(context, word, this.store.settings().ipaAccent);
    if (file.length > 0) {
      AudioFacade.playRawFile(context, file);
      return;
    }
    AudioFacade.speak(word);
  }

  private toggleFaq(index: number): void {
    this.openIndex = this.openIndex === index ? -1 : index;
  }

  @Builder
  soundChip(symbol: string) {
    Column({ space: 2 }) {
      Text(displayPhoneme(symbol))
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(phonemeTypeColorFor(symbol))
      if (phonemeUkText(symbol).length > 0) {
        Text(phonemeUkText(symbol))
          .fontSize(10)
          .fontColor(phonemeTypeColorFor(symbol))
          .opacity(0.75)
      }
    }
    .padding({ left: 14, right: 14, top: 6, bottom: 6 })
    .backgroundColor(phonemeTypeBgFor(symbol))
    .borderRadius(12)
    .onClick(() => this.playSymbol(symbol))
  }

  @Builder
  wordChip(word: string) {
    Column({ space: 2 }) {
      Text(word)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      if (this.ipaOf(word).length > 0) {
        Text(this.ipaOf(word))
          .fontSize(11)
          .fontColor(Palette.sub)
      }
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .backgroundColor(Palette.surface)
    .borderRadius(10)
    .onClick(() => this.speakWord(word))
  }

  @Builder
  pairCard(pair: MinimalPair) {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        this.soundChip(pair.left)
        Text(this.t('vs', '对'))
          .fontSize(11)
          .fontColor(Palette.sub)
        this.soundChip(pair.right)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Text(this.lang(pair.en, pair.zh))
        .fontSize(12)
        .fontColor(Palette.sub)
        .lineHeight(18)
        .width('100%')

      Column({ space: 8 }) {
        ForEach(pair.words, (item: PairWord) => {
          Row({ space: 8 }) {
            this.wordChip(item.left)
            this.wordChip(item.right)
          }
          .width('100%')
        }, (item: PairWord) => `${item.left}|${item.right}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .border({ width: 1, color: Palette.line })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  faqRow(item: GuideFaq, index: number) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(this.lang(item.questionEn, item.questionZh))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
          .layoutWeight(1)
        Text(this.openIndex === index ? '\u2212' : '+')
          .fontSize(16)
          .fontColor(Palette.primary)
      }
      .width('100%')

      if (this.openIndex === index) {
        Text(this.lang(item.answerEn, item.answerZh))
          .fontSize(13)
          .fontColor(Palette.sub)
          .lineHeight(20)
          .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .border({ width: 1, color: Palette.line })
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => this.toggleFaq(index))
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Minimal pairs & FAQ', '易混音与常见问题'))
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
        Column({ space: 18 }) {
          Column({ space: 4 }) {
            Text(this.t('Minimal pairs', '易混音对比'))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.t('Tap a sound to hear it, tap a word to hear the word.',
              '点音标听单音，点单词听整词。'))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          ForEach(MINIMAL_PAIRS, (pair: MinimalPair) => {
            this.pairCard(pair)
          }, (pair: MinimalPair) => `${pair.left}|${pair.right}`)

          Divider().color(Palette.line)

          Column({ space: 4 }) {
            Text(this.t('Common questions', '国际音标学习常见问题'))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          ForEach(PHONETICS_FAQ, (item: GuideFaq, index: number) => {
            this.faqRow(item, index)
          }, (item: GuideFaq) => item.questionEn)
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
