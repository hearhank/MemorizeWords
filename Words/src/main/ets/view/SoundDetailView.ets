import { AppStore } from '../data/AppStore';
import { PHONEMES, PhonemeInfo, displayPhoneme } from '../data/PhonemeData';
import { SessionCard } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette } from '../common/Ui';

@Component
export struct SoundDetailView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  symbol: string = '';
  onBack: () => void = () => {};
  onPractice: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  aboutToAppear(): void {
    TtsService.get().ensure();
  }

  private info(): PhonemeInfo | undefined {
    return PHONEMES.find((p: PhonemeInfo) => p.symbol === this.symbol);
  }

  private descriptionText(): string {
    const info = this.info();
    return info ? info.description : '';
  }

  private examples(): SessionCard[] {
    const child = this.store.activeChild();
    if (!child) {
      return [];
    }
    return this.store.phonemeExamples(child.id, this.symbol);
  }

  private mastered(): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    const review = this.store.phonemeReview(child.id, this.symbol);
    return review !== undefined && review.mastered;
  }

  private listenExamples(): void {
    const words: string[] = [];
    for (const example of this.examples()) {
      words.push(example.word);
    }
    if (words.length > 0) {
      TtsService.get().speak(words.join(', '));
    } else {
      this.onToast('No example words yet.');
    }
  }

  build() {
    Column() {
      Row() {
        Text('Back')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text('Sound card')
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
          Column({ space: 8 }) {
            Text(displayPhoneme(this.symbol))
              .fontSize(64)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.descriptionText())
              .fontSize(14)
              .fontColor(Palette.sub)
            Text(this.mastered() ? 'Mastered' : 'Learning')
              .fontSize(11)
              .fontColor(this.mastered() ? Palette.success : Palette.primary)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(this.mastered() ? Palette.successSoft : Palette.primarySoft)
              .borderRadius(8)
          }
          .width('100%')
          .padding(24)
          .backgroundColor(Palette.surface)
          .borderRadius(22)

          Row() {
            Text('Example words')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            Blank()
            Text('Listen to all')
              .fontSize(13)
              .fontColor(Palette.primary)
              .onClick(() => this.listenExamples())
          }
          .width('100%')

          Column({ space: 8 }) {
            ForEach(this.examples(), (example: SessionCard) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(example.word)
                    .fontSize(17)
                    .fontColor(Palette.ink)
                  if (example.ipa.length > 0) {
                    Text(example.ipa)
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                Blank()
                if (example.meaning.length > 0) {
                  Text(example.meaning)
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .maxLines(2)
                    .layoutWeight(1)
                    .textAlign(TextAlign.End)
                }
                Text('Listen')
                  .fontSize(11)
                  .fontColor(Palette.primary)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(8)
                  .onClick(() => TtsService.get().speak(example.word))
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (example: SessionCard, index: number) => `${index}_${example.word}`)
          }
          .width('100%')

          AppButton({
            label: 'Practice this sound',
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => this.onPractice()
          })

          Text('Learning card: listen and notice the sound. Practice is a separate card.')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .padding({ bottom: 28 })
        }
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
