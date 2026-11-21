import { AppStore } from '../data/AppStore';
import { findEntry } from '../logic/Scheduler';
import { Palette } from './Ui';

@Component
export struct TappableText {
  store: AppStore = AppStore.get();
  text: string = '';
  fontSize: number = 16;
  color: string = Palette.ink;
  linkColor: string = Palette.primary;
  onWord: (word: string) => void = () => {};

  private tokens(): string[] {
    return this.text.split(' ');
  }

  private clean(token: string): string {
    return token.replace(/[^A-Za-z'-]/g, '').toLowerCase();
  }

  private isKnown(token: string): boolean {
    const word = this.clean(token);
    if (word.length === 0) {
      return false;
    }
    return findEntry(this.store.state, word) !== undefined;
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      ForEach(this.tokens(), (token: string, index: number) => {
        if (this.isKnown(token)) {
          Text(token)
            .fontSize(this.fontSize)
            .fontColor(this.linkColor)
            .decoration({ type: TextDecorationType.Underline, color: this.linkColor })
            .margin({ right: 5, bottom: 2 })
            .onClick(() => this.onWord(this.clean(token)))
        } else {
          Text(token)
            .fontSize(this.fontSize)
            .fontColor(this.color)
            .margin({ right: 5, bottom: 2 })
        }
      }, (token: string, index: number) => `${index}_${token}`)
    }
    .width('100%')
  }
}
