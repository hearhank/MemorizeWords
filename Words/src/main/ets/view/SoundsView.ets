import { AppStore } from '../data/AppStore';
import { ALPHABET, LetterInfo, letterIpa } from '../data/AlphabetData';
import { PHONEMES, PHONEME_GROUPS, PhonemeInfo, displayPhoneme, phonemeGroupBg,
  phonemeGroupColor } from '../data/PhonemeData';
import { ReviewState } from '../model/Models';
import { Palette, SectionTitle } from '../common/Ui';
import { isChinese, tr } from '../common/I18n';

@Component
export struct SoundsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onOpenSound: (symbol: string) => void = () => {};
  onOpenLetter: (letter: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private groupLabel(group: string): string {
    if (!isChinese(this.store)) {
      return group;
    }
    if (group === 'Short Vowels') {
      return '短元音';
    }
    if (group === 'Long Vowels') {
      return '长元音';
    }
    if (group === 'Diphthongs') {
      return '双元音';
    }
    return '辅音';
  }

  private masteredCount(): number {
    const user = this.store.activeUser();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const info of PHONEMES) {
      const review = this.store.phonemeReview(user.id, info.symbol);
      if (review && review.mastered) {
        count += 1;
      }
    }
    return count;
  }

  private groupItems(group: string): PhonemeInfo[] {
    return PHONEMES.filter((p: PhonemeInfo) => p.group === group);
  }

  private letterIpaText(letter: string): string {
    return letterIpa(letter, this.store.settings().ipaAccent);
  }

  private isMastered(symbol: string): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    const review: ReviewState | undefined = this.store.phonemeReview(user.id, symbol);
    return review !== undefined && review.mastered;
  }

  private hasProgress(symbol: string): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    return this.store.phonemeReview(user.id, symbol) !== undefined;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this.t('Sounds', '音标'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t('All 48 IPA sounds are open to every user. Tap one to listen and practise.',
            '48 个国际音标对所有用户开放。点击任意音标即可学习与练习。'))
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
          Text(this.t(`${this.masteredCount()} of 48 sounds mastered`,
            `已掌握 ${this.masteredCount()} / 48 个音标`))
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        Column({ space: 10 }) {
          SectionTitle({ title: this.t('Letters', '字母') })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(ALPHABET, (item: LetterInfo) => {
              Column({ space: 2 }) {
                Text(item.letter)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.ink)
                if (this.letterIpaText(item.letter).length > 0) {
                  Text(this.letterIpaText(item.letter))
                    .fontSize(9)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .width(54)
              .height(56)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(Palette.chipBg)
              .borderRadius(14)
              .margin({ right: 6, bottom: 6 })
              .onClick(() => this.onOpenLetter(item.letter))
            }, (item: LetterInfo) => item.letter)
          }
          .width('100%')
        }
        .width('100%')

        ForEach(PHONEME_GROUPS, (group: string) => {
          Column({ space: 10 }) {
            SectionTitle({ title: this.groupLabel(group) })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.groupItems(group), (info: PhonemeInfo) => {
                Column({ space: 3 }) {
                  Text(displayPhoneme(info.symbol))
                    .fontSize(21)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.groupColor(info.group))
                    .decoration({ type: TextDecorationType.Underline, color: this.groupColor(info.group) })
                  Text(this.statusText(info.symbol))
                    .fontSize(9)
                    .fontColor(this.statusColor(info.symbol))
                }
                .width(70)
                .height(62)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.groupBg(info.group))
                .borderRadius(16)
                .border({ width: this.isMastered(info.symbol) ? 1.5 : 0, color: Palette.success })
                .margin({ right: 8, bottom: 8 })
                .onClick(() => this.onOpenSound(info.symbol))
              }, (info: PhonemeInfo) => info.symbol)
            }
            .width('100%')
          }
          .width('100%')
        })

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
