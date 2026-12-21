import { AppStore } from '../data/AppStore';
import { ALPHABET, LetterInfo, letterIpa } from '../data/AlphabetData';
import { accentOf, accentTagOf, ttsLanguageForAccent, ttsPersonOf, ttsRateOf } from '../model/Models';
import { AudioFacade } from '../service/AudioFacade';
import { PHONEME_GROUPS, PhonemeTile, displayIpaByAccent, displayPhoneme, phonemeGroupBg,
  phonemeGroupColor, phonemeTilesForAccent } from '../data/PhonemeData';
import { Palette, SectionTitle } from '../common/Ui';
import { PHONEME_MAX_SCORE } from '../logic/PhonemePlan';
import { isChinese, tr } from '../common/I18n';

// 瓦片尺寸：音标格与字母格共用一套，四列布局的高度按行数算
const TILE_HEIGHT: number = 56;
const TILE_GAP: number = 8;

@Component
export struct SoundsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  // 口音必须落在 @State 上：只读 store.settings() 不会触发重绘，
  // 设置页改完口音返回本页时，音标格会停在旧写法
  @State accentValue: string = 'us';
  onOpenSound: (symbol: string) => void = () => {};
  onOpenLetter: (letter: string) => void = () => {};
  onOpenGuide: () => void = () => {};
  // 自然拼读页：从音标标签进入，页面自己拉取学练、不占轮次
  onOpenPhonics: () => void = () => {};
  onChange: () => void = () => {};

  aboutToAppear(): void {
    this.accentValue = this.store.settings().ipaAccent;
  }

  // 设置写入后 stateRev 自增：在这里把口音同步成 @State，整块音标格按新口音重算
  private onRevisionChanged(): void {
    const next = this.store.settings().ipaAccent;
    if (next !== this.accentValue) {
      this.accentValue = next;
    }
  }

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

  // 音标格跟着设置里的口音走：英式一套写法，美式一套写法，进度共用同一个 key
  private accent(): string {
    return this.accentValue;
  }

  private accentColor(): string {
    return this.accent() === 'uk' ? Palette.ukAccent : Palette.usAccent;
  }

  // 快速切换口音：与设置页同一口径，音标显示与 TTS 语言一起改
  private switchAccent(): void {
    const nextAccent = accentOf(this.accentValue) === 'uk' ? 'us' : 'uk';
    this.accentValue = nextAccent;
    const next = this.store.settings();
    next.ipaAccent = nextAccent;
    const user = this.store.activeUser();
    if (user) {
      AudioFacade.configure(ttsRateOf(user), ttsPersonOf(user), ttsLanguageForAccent(nextAccent));
    }
    this.store.updateSettings(next).then(() => {
      this.onChange();
    });
  }

  // 标题行右上角的 switchbox：轨道与圆点始终用口音色，不置灰
  @Builder
  accentSwitch() {
    Stack({ alignContent: this.accent() === 'us' ? Alignment.End : Alignment.Start }) {
      Row() {
        Text(accentTagOf(this.accent()))
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentColor())
      }
      .width(24)
      .height(24)
      .borderRadius(12)
      .backgroundColor(Palette.surface)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width(52)
    .height(28)
    .padding(2)
    .borderRadius(14)
    .backgroundColor(this.accentColor())
    .onClick(() => this.switchAccent())
  }

  private tiles(): PhonemeTile[] {
    return phonemeTilesForAccent(this.accent());
  }

  private masteredCount(): number {
    const user = this.store.activeUser();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const tile of this.tiles()) {
      if (this.store.phonemeScore(user.id, tile.key) >= PHONEME_MAX_SCORE) {
        count += 1;
      }
    }
    return count;
  }

  private groupItems(group: string): PhonemeTile[] {
    return this.tiles().filter((tile: PhonemeTile) => tile.info.group === group);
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
    const accent = this.store.settings().ipaAccent;
    return displayIpaByAccent(letterIpa(letter, accent), accent);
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
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Text(this.t('Sounds', '音标'))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Blank()
            // 整块音标格共用一个口音：英式印英式写法，美式印美式写法
            this.accentSwitch()
          }
          .width('100%')
          // 描述只留一句：数量与掌握情况交给下面的进度条
          Text(this.t('Tap a sound to listen and practise.', '点击任意音标即可听音与练习。'))
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
          Row({ space: 10 }) {
            // 掌握进度：已掌握项数 / 当前口音的项数，替代原来的「已掌握 0 / 48」文字
            Progress({ value: this.masteredCount(), total: this.tiles().length, type: ProgressType.Linear })
              .color(Palette.primary)
              .backgroundColor(Palette.primarySoft)
              .style({ strokeWidth: 6 })
              .layoutWeight(1)
            Row({ space: 4 }) {
              Text(this.t('Similar sounds', '相似音对比'))
                .fontSize(13)
                .fontColor(Palette.primary)
              Text('\u203a')
                .fontSize(13)
                .fontColor(Palette.primary)
            }
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.onOpenGuide())
            Row({ space: 4 }) {
              Text(this.t('Phonics', '自然拼读'))
                .fontSize(13)
                .fontColor(Palette.primary)
              Text('\u203a')
                .fontSize(13)
                .fontColor(Palette.primary)
            }
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.onOpenPhonics())
          }
          .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        ForEach(PHONEME_GROUPS, (group: string) => {
          Column({ space: 10 }) {
            SectionTitle({ title: this.groupLabel(group) })
            // 四列等宽、行列间距相同，左右边距由页面 padding 对称给出
            Grid() {
              ForEach(this.groupItems(group), (tile: PhonemeTile) => {
                GridItem() {
                  Column({ space: 2 }) {
                    // 格子只印音标本身：写法已按设置口音切换，不再需要美式小标
                    Text(displayPhoneme(tile.symbol))
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.groupColor(tile.info.group))
                      .textAlign(TextAlign.Center)
                      .maxLines(2)
                      .decoration({ type: TextDecorationType.Underline, color: this.groupColor(tile.info.group) })
                    Text(this.statusText(tile.key))
                      .fontSize(10)
                      .fontColor(this.statusColor(tile.key))
                  }
                  .width('100%')
                  .height(TILE_HEIGHT)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(this.groupBg(tile.info.group))
                  .borderRadius(14)
                  .border({ width: this.isMastered(tile.key) ? 1.5 : 0, color: Palette.success })
                  .onClick(() => this.onOpenSound(tile.key))
                }
              }, (tile: PhonemeTile) => `${tile.key}|${tile.symbol}`)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr')
            .columnsGap(TILE_GAP)
            .rowsGap(TILE_GAP)
            .height(this.groupGridHeight(group))
            .width('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          }
          .width('100%')
        })

        Column({ space: 10 }) {
          Row({ space: 6 }) {
            SectionTitle({ title: this.t('Letters', '字母') })
            Blank()
            // 字母音标跟设置口音走，整块共用一个口音，在标题处标一次
            Text(accentTagOf(this.accent()))
              .fontSize(10)
              .fontColor(Palette.sub)
          }
          .width('100%')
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
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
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
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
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
