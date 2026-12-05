import { AppStore } from '../data/AppStore';
import { ALPHABET, LetterInfo, letterIpa } from '../data/AlphabetData';
import { PHONEMES, PHONEME_GROUPS, PHONEME_US_BADGE, PhonemeInfo, displayIpa, displayPhoneme, phonemeGroupBg,
  phonemeGroupColor, phonemeUsOnly, phonemeUsText } from '../data/PhonemeData';
import { Palette, SectionTitle } from '../common/Ui';
import { PHONEME_MAX_SCORE } from '../logic/PhonemePlan';
import { isChinese, tr } from '../common/I18n';

// 瓦片尺寸：音标格与字母格共用一套，四列布局的高度按行数算
const TILE_HEIGHT: number = 56;
const TILE_GAP: number = 8;

@Component
export struct SoundsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onOpenSound: (symbol: string) => void = () => {};
  onOpenLetter: (letter: string) => void = () => {};
  onOpenGuide: () => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private groupLabel(group: string): string {
    if (!isChinese(this.store)) {
      return group;
    }
    if (group === 'Long Vowels') {
      return '长单元音';
    }
    if (group === 'Short Vowels') {
      return '短单元音';
    }
    if (group === 'Closing Diphthongs') {
      return '合口双元音';
    }
    if (group === 'Centring Diphthongs') {
      return '集中双元音';
    }
    if (group === 'R-colored Vowels') {
      return '卷舌元音';
    }
    if (group === 'Plosives') {
      return '爆破音';
    }
    if (group === 'Fricatives') {
      return '摩擦音';
    }
    if (group === 'Affricates') {
      return '破擦音';
    }
    if (group === 'Nasals') {
      return '鼻音';
    }
    if (group === 'Lateral') {
      return '舌边音';
    }
    return '半元音';
  }

  private masteredCount(): number {
    const user = this.store.activeUser();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const info of PHONEMES) {
      if (this.store.phonemeScore(user.id, info.symbol) >= PHONEME_MAX_SCORE) {
        count += 1;
      }
    }
    return count;
  }

  private groupItems(group: string): PhonemeInfo[] {
    return PHONEMES.filter((p: PhonemeInfo) => p.group === group);
  }

  // Grid 在 Scroll 里必须给定高度，否则不会撑开；行数按四列向上取整
  private groupGridHeight(group: string): number {
    const count = this.groupItems(group).length;
    const rows = Math.max(1, Math.ceil(count / 4));
    return rows * TILE_HEIGHT + (rows - 1) * TILE_GAP;
  }

  private letterGridHeight(): number {
    const rows = Math.ceil(ALPHABET.length / 4);
    return rows * TILE_HEIGHT + (rows - 1) * TILE_GAP;
  }

  private letterIpaText(letter: string): string {
    return displayIpa(letterIpa(letter, this.store.settings().ipaAccent));
  }

  private isMastered(symbol: string): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    return this.store.phonemeScore(user.id, symbol) >= PHONEME_MAX_SCORE;
  }

  private hasProgress(symbol: string): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    return this.store.phonemeSeen(user.id, symbol);
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this.t('Sounds', '音标'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t(`All ${PHONEMES.length} IPA sounds are open to every user. Tap one to listen and practise.`,
            `${PHONEMES.length} 个国际音标对所有用户开放。点击任意音标即可学习与练习。`))
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
          Text(this.t(`${this.masteredCount()} of ${PHONEMES.length} sounds mastered`,
            `已掌握 ${this.masteredCount()} / ${PHONEMES.length} 个音标`))
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        Row({ space: 6 }) {
          Text(this.t('Minimal pairs & FAQ', '易混音对比与常见问题'))
            .fontSize(13)
            .fontColor(Palette.primary)
          Text('\u203a')
            .fontSize(13)
            .fontColor(Palette.primary)
        }
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .alignSelf(ItemAlign.Start)
        .onClick(() => this.onOpenGuide())

        ForEach(PHONEME_GROUPS, (group: string) => {
          Column({ space: 10 }) {
            SectionTitle({ title: this.groupLabel(group) })
            // 四列等宽、行列间距相同，左右边距由页面 padding 对称给出
            Grid() {
              ForEach(this.groupItems(group), (info: PhonemeInfo) => {
                GridItem() {
                  Column({ space: 2 }) {
                    Row({ space: 3 }) {
                      Text(displayPhoneme(info.symbol))
                        .fontSize(20)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.groupColor(info.group))
                        .textAlign(TextAlign.Center)
                        .maxLines(2)
                        .decoration({ type: TextDecorationType.Underline, color: this.groupColor(info.group) })
                      // 格子窄：只写美式写法，不带 US；美式专用音（ɚ）没写法可写，保留 US
                      if (phonemeUsText(info.symbol).length > 0) {
                        Text(phonemeUsText(info.symbol))
                          .fontSize(16)
                          .fontColor(Palette.sub)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      } else if (phonemeUsOnly(info.symbol)) {
                        Text(PHONEME_US_BADGE)
                          .fontSize(12)
                          .fontColor(Palette.sub)
                          .maxLines(1)
                      }
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Bottom)
                    .width('100%')
                    .justifyContent(FlexAlign.Center)
                    Text(this.statusText(info.symbol))
                      .fontSize(10)
                      .fontColor(this.statusColor(info.symbol))
                  }
                  .width('100%')
                  .height(TILE_HEIGHT)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(this.groupBg(info.group))
                  .borderRadius(14)
                  .border({ width: this.isMastered(info.symbol) ? 1.5 : 0, color: Palette.success })
                  .onClick(() => this.onOpenSound(info.symbol))
                }
              }, (info: PhonemeInfo) => info.symbol)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr')
            .columnsGap(TILE_GAP)
            .rowsGap(TILE_GAP)
            .height(this.groupGridHeight(group))
            .width('100%')
            .scrollBar(BarState.Off)
          }
          .width('100%')
        })

        Column({ space: 10 }) {
          SectionTitle({ title: this.t('Letters', '字母') })
          // 与音标格同一套栅格：四列等宽、同高、同圆角，两块区域尺寸一致
          Grid() {
            ForEach(ALPHABET, (item: LetterInfo) => {
              GridItem() {
                Column({ space: 2 }) {
                  Text(item.letter)
                    .fontSize(21)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(Palette.ink)
                  if (this.letterIpaText(item.letter).length > 0) {
                    Text(this.letterIpaText(item.letter))
                      .fontSize(10)
                      .fontColor(Palette.sub)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .width('100%')
                .height(TILE_HEIGHT)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(Palette.chipBg)
                .borderRadius(14)
                .onClick(() => this.onOpenLetter(item.letter))
              }
            }, (item: LetterInfo) => item.letter)
          }
          .columnsTemplate('1fr 1fr 1fr 1fr')
          .columnsGap(TILE_GAP)
          .rowsGap(TILE_GAP)
          .height(this.letterGridHeight())
          .width('100%')
          .scrollBar(BarState.Off)
        }
        .width('100%')

        Text(this.t('Sounds are shared content. Progress is saved for the current user.',
          '音标是共享内容，学习进度按当前用户保存。'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .padding({ top: 4, bottom: 24 })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
  }

  private groupBg(group: string): string {
    return phonemeGroupBg(group);
  }

  private groupColor(group: string): string {
    return phonemeGroupColor(group);
  }

  private statusText(symbol: string): string {
    if (this.isMastered(symbol)) {
      return this.t('mastered', '已掌握');
    }
    if (this.hasProgress(symbol)) {
      return this.t('learning', '学习中');
    }
    return this.t('new', '新');
  }

  private statusColor(symbol: string): string {
    if (this.isMastered(symbol)) {
      return Palette.success;
    }
    if (this.hasProgress(symbol)) {
      return Palette.primary;
    }
    return Palette.sub;
  }
}
