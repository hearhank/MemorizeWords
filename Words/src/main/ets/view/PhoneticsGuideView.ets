import { AppStore } from '../data/AppStore';
import { GuideFaq, MINIMAL_PAIRS, MinimalPair, PAIR_WORD_IPA, PairIpa, PairWord, PHONETICS_FAQ } from '../data/PhoneticsGuide';
import {
  displayPhoneme, displayUkIpa, displayUsIpa, phonemeSymbolFor, phonemeTypeBgFor, phonemeTypeColorFor
} from '../data/PhonemeData';
import { accentOf, accentTagOf, normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { AudioFacade } from '../service/AudioFacade';
import { wordAudioFile } from '../data/WordAudioFiles';
import { Palette, SpeakerButton } from '../common/Ui';
import { isChinese, tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';

// 易混音对比 + 国际音标常见问题：从音标 tab 下面的入口进入
@Component
export struct PhoneticsGuideView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  // 一次只展开一条，避免长答案把整页撑开
  @State openIndex: number = -1;

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 这个单词会放音频文件还是交给 TTS：用于给播放按钮描边
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  private lang(en: string, zh: string): string {
    return isChinese(this.store) ? zh : en;
  }

  // 音标后补 UK / US 注脚：这一行到底是哪一套
  private withTag(ipa: string, accent: string): string {
    if (ipa.length === 0) {
      return '';
    }
    return `${ipa} ${accentTagOf(accent)}`;
  }

  // 例词音标跟当前口音走。美式字段的裸 i / 裸 e 要借英式字段展开（sheep 写作 /ʃip/），
  // 直接走 displayIpa 会被归一成 /ʃɪp/，和 ship 撞成一样
  private ipaOf(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    if (entry !== undefined) {
      if (this.store.settings().ipaAccent === 'us' && entry.ipaUs.length > 0) {
        const us = displayUsIpa(entry.ipaUs, entry.ipa);
        if (us.length > 0) {
          return this.withTag(us, 'us');
        }
      }
      const uk = displayUkIpa(entry.ipa);
      if (uk.length > 0) {
        return this.withTag(uk, 'uk');
      }
    }
    const fallback: PairIpa | undefined = PAIR_WORD_IPA.get(normWord(word));
    if (fallback === undefined) {
      return '';
    }
    if (this.store.settings().ipaAccent === 'us' && fallback.us.length > 0) {
      return this.withTag(displayUsIpa(fallback.us, fallback.uk), 'us');
    }
    return this.withTag(displayUkIpa(fallback.uk), 'uk');
  }

  // 最小对立组用英式符号标注；美式界面下把英式专有音换成对应美式写法
  private pairSymbol(symbol: string): string {
    if (symbol === 'ɒ' && this.store.settings().ipaAccent !== 'uk') {
      return 'ɑː';
    }
    return symbol;
  }

  private playSymbol(symbol: string): void {
    const shown = this.pairSymbol(symbol);
    AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, shown);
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
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, word,
      this.store.settings().ipaAccent);
  }

  private toggleFaq(index: number): void {
    this.openIndex = this.openIndex === index ? -1 : index;
  }

  @Builder
  soundChip(symbol: string) {
    Column({ space: 2 }) {
      // 只印设置口音对应的那个符号；该音在这套口音里不存在时不显示
      if (phonemeSymbolFor(this.pairSymbol(symbol), this.store.settings().ipaAccent).length > 0) {
        Text(displayPhoneme(phonemeSymbolFor(this.pairSymbol(symbol), this.store.settings().ipaAccent)))
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(phonemeTypeColorFor(this.pairSymbol(symbol)))
      }
    }
    .width(72)
    .height(54)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(phonemeTypeBgFor(this.pairSymbol(symbol)))
    .borderRadius(12)
    .onClick(() => this.playSymbol(symbol))
  }

  @Builder
  wordItem(word: string) {
    Row({ space: 6 }) {
      Column({ space: 2 }) {
        Text(word)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.primary)
          .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.ipaOf(word).length > 0) {
          Text(this.ipaOf(word))
            .fontSize(12)
            .fontColor(Palette.sub)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => this.onOpenWord(word))

      SpeakerButton({
        canPlay: !this.audioBusy,
        diameter: 30,
        source: this.wordSource(word),
        accent: accentOf(this.store.settings().ipaAccent),
        playKey: AudioFacade.playKeyWord(word, this.store.settings().ipaAccent),
        onTap: () => this.speakWord(word)
      })
    }
    .layoutWeight(1)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.SpaceBetween)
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
          Row({ space: 10 }) {
            this.wordItem(item.left)
            this.wordItem(item.right)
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
            Text(this.t('Tap a sound to hear it; tap a word for its card, or the speaker to hear it.',
              '点音标听单音；点单词看卡片，点喇叭听整词。'))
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
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
