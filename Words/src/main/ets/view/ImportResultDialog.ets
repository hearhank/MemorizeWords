import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 导入结果：导入数量与词典缺词一次说清，缺词可以直接跳到补全页
@CustomDialog
export struct ImportResultDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  imported: number = 0;
  duplicates: number = 0;
  skipped: number = 0;
  missing: string[] = [];
  onOpenMissing: () => void = () => {};
  onClosed: () => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private summary(): string {
    let text = this.t(`${this.imported} words imported`,
      `已导入 ${this.imported} 个词`);
    if (this.duplicates > 0) {
      text += this.t(` · ${this.duplicates} duplicates skipped`,
        ` · 跳过 ${this.duplicates} 个重复词`);
    }
    if (this.skipped > 0) {
      text += this.t(` · ${this.skipped} invalid lines skipped`,
        ` · 跳过 ${this.skipped} 行无效内容`);
    }
    return text;
  }

  private shownMissing(): string[] {
    return this.missing.slice(0, 10);
  }

  private restCount(): number {
    return this.missing.length > 10 ? this.missing.length - 10 : 0;
  }

  build() {
    Column({ space: 14 }) {
      Text(this.t('Import finished', '导入完成'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width('100%')
      Text(this.summary())
        .fontSize(13)
        .fontColor(Palette.sub)
        .lineHeight(20)
        .width('100%')

      if (this.missing.length > 0) {
        Column({ space: 8 }) {
          Text(this.t(`${this.missing.length} words are not in the dictionary`,
            `${this.missing.length} 个词词典未收录`))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.danger)
            .width('100%')
          Text(this.t('They are in your library but have no meaning or sound yet. Look them up online to fill in the entry.',
            '这些词已按拼写加入词库，但还没有释义与音标。可以在线查询后写入词典。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(18)
            .width('100%')
          Column({ space: 4 }) {
            ForEach(this.shownMissing(), (word: string) => {
              Text(word)
                .fontSize(13)
                .fontColor(Palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }, (word: string, index: number) => `${index}_${word}`)
            if (this.restCount() > 0) {
              Text(this.t(`…and ${this.restCount()} more`, `…还有 ${this.restCount()} 个`))
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
            }
          }
          .width('100%')
          .padding(12)
          .backgroundColor(Palette.chipBg)
          .borderRadius(12)
        }
        .width('100%')
      }

      Text(this.t('Export a backup once you are happy with the result.',
        '确认无误后建议导出一次备份。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')

      if (this.missing.length > 0) {
        Row({ space: 10 }) {
          Column() {
            AppButton({
              label: this.t('Close', '关闭'),
              bg: Palette.chipBg,
              fg: Palette.ink,
              buttonHeight: 44,
              onTap: () => this.onClosed()
            })
          }
          .layoutWeight(1)

          Column() {
            AppButton({
              label: this.t('Fill in missing words', '去补全缺词'),
              buttonHeight: 44,
              onTap: () => this.onOpenMissing()
            })
          }
          .layoutWeight(1.4)
        }
        .width('100%')
      } else {
        AppButton({
          label: this.t('Done', '知道了'),
          buttonHeight: 44,
          onTap: () => this.onClosed()
        })
      }
    }
    .width('86%')
    .padding(20)
    .backgroundColor(Palette.surface)
    .borderRadius(20)
  }
}
