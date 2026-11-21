import { Palette } from './Ui';

@Component
export struct TappableText {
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

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      ForEach(this.tokens(), (token: string, index: number) => {
        if (this.clean(token).length > 0) {
          Text(token)
            .fontSize(this.fontSize)
            .fontColor(this.linkColor)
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
