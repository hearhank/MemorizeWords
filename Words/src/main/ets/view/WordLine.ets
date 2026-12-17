import { phonemeTypeColorFor } from '../data/PhonemeData';
import { WordPiece, wordPieces } from '../logic/PhonemeAlign';
import { Palette } from '../common/Ui';

// 单词标题：整词显示，点击后按音标切块着色，不发音的字母加删除线；再点收回
@Preview
@Component
export struct WordLine {
  @Prop word: string = '';
  @Prop ipa: string = '';
  @Prop symbols: string[] = [];
  @Prop expanded: boolean = false;
  // 整词状态下允许的行数：学习卡固定一行，浏览卡片可以折行
  lines: number = 1;
  onToggle: (expanded: boolean) => void = () => {};

  private pieces(): WordPiece[] {
    return wordPieces(this.word, this.ipa, this.symbols);
  }

  build() {
    if (this.expanded && this.pieces().length > 0) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
        ForEach(this.pieces(), (piece: WordPiece, index: number) => {
          Text(piece.text)
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor(piece.silent ? Palette.sub : phonemeTypeColorFor(piece.symbol))
            .decoration({
              type: piece.silent ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: Palette.sub
            })
            .margin({ left: 2, right: 2 })
        }, (piece: WordPiece, index: number) => `${index}_${piece.text}`)
      }
      .width('100%')
      .onClick(() => this.onToggle(false))
    } else {
      Text(this.word)
        .fontSize(42)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
        .textAlign(TextAlign.Center)
        .width('100%')
        .maxLines(this.lines)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .onClick(() => this.onToggle(!this.expanded))
    }
  }
}
