import { AppStore } from '../data/AppStore';
import {
  DEFAULT_LOOKUP_URL, LOOKUP_SOURCE_CAMBRIDGE, LOOKUP_SOURCE_CUSTOM, LOOKUP_SOURCE_YOUDAO,
  lookupSourceOf, lookupUrlError
} from '../logic/DictionaryLookup';
import { OnlineLookup } from '../service/OnlineLookup';
import { AppButton, Palette, SectionTitle } from '../common/Ui';
import { tr } from '../common/I18n';
import { WordLookupDialog } from './WordLookupDialog';

// 设置页「在线查词」分区：接口地址、允许域名、在线添加词条。
// 开关、读写与校验都收在本组件内，SettingsView 只负责决定当前进的是哪个分区。
@Component
export struct LookupSettingsSection {
  store: AppStore = AppStore.get();
  // 当前分区由 SettingsView 传入：普通成员只在创建时赋值，切分区不会同步，必须用 @Prop
  @Prop section: string = '';
  onToast: (message: string) => void = () => {};
  onChange: () => void = () => {};

  @State lookupSource: string = LOOKUP_SOURCE_YOUDAO;
  @State lookupUrl: string = '';
  @State lookupHosts: string = '';
  // '' / 'scheme' / 'chars' / 'host'，用于设置页即时校验
  @State lookupError: string = '';
  @State lookupSaved: boolean = false;
  // 在线查词是否可用：整个分区（连同入口）都由它决定。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }

  private lookupDialog: CustomDialogController = new CustomDialogController({
    builder: WordLookupDialog({
      onSaved: () => {
        this.onToast(this.t('Entry saved', '词条已保存'));
        this.onChange();
      },
      onClosed: (): void => {
        this.lookupDialog.close();
      },
      onToast: (message: string) => this.onToast(message)
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  aboutToAppear(): void {
    const settings = this.store.settings();
    this.lookupSource = lookupSourceOf(settings.lookupSource);
    this.lookupUrl = settings.lookupUrl;
    this.lookupHosts = settings.lookupHosts;
    this.lookupError = this.lookupSource === LOOKUP_SOURCE_CUSTOM
      ? lookupUrlError(settings.lookupUrl, settings.lookupHosts) : '';
  }

  private t(en: string, zhText: string): string {
    return tr(this.store, en, zhText);
  }

  // 保存来源；自定义来源才校验并写入地址与白名单
  private saveLookup(): void {
    const next = this.store.settings();
    const kind = lookupSourceOf(this.lookupSource);
    if (kind === LOOKUP_SOURCE_CUSTOM) {
      const trimmed = this.lookupUrl.trim();
      const extra = this.lookupHosts.trim();
      const error = lookupUrlError(trimmed.length > 0 ? trimmed : DEFAULT_LOOKUP_URL, extra);
      this.lookupError = error;
      if (error.length > 0) {
        return;
      }
      next.lookupUrl = trimmed.length > 0 ? trimmed : DEFAULT_LOOKUP_URL;
      next.lookupHosts = extra;
      this.lookupUrl = next.lookupUrl;
    } else {
      this.lookupError = '';
    }
    next.lookupSource = kind;
    this.lookupSource = kind;
    this.lookupSaved = true;
    this.store.updateSettings(next).then(() => {
      this.onChange();
    });
  }

  private sourceHint(): string {
    if (this.lookupSource === LOOKUP_SOURCE_CAMBRIDGE) {
      return this.t('Cambridge word page. IPA is taken from the strong form when both strong and weak exist.',
        '剑桥词典词条页，英美音标分别取；同时有 strong / weak 时只取 strong。');
    }
    if (this.lookupSource === LOOKUP_SOURCE_CUSTOM) {
      return this.t('Use {word} as the placeholder in the lookup URL. JSON dictionaries such as Youdao work best.',
        '查词地址用 {word} 作为占位符，推荐使用有道等 JSON 词典接口。');
    }
    return this.t('Youdao JSON API. Strong-form entries are stored as-is.',
      '有道 JSON 接口，原样返回词典收录的音标。');
  }

  @Builder
  sourceChip(value: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.lookupSource === value ? Palette.primary : Palette.sub)
      .backgroundColor(this.lookupSource === value ? Palette.primarySoft : Palette.surface)
      .borderRadius(10)
      .padding({ left: 14, right: 14, top: 9, bottom: 9 })
      .onClick(() => {
        this.lookupSource = value;
        this.lookupSaved = false;
        if (value !== LOOKUP_SOURCE_CUSTOM) {
          this.lookupError = '';
        }
      })
  }

  build() {
    Column({ space: 10 }) {
      SectionTitle({ title: this.t('Online word lookup', '在线查词') })
      Row({ space: 8 }) {
        this.sourceChip(LOOKUP_SOURCE_YOUDAO, this.t('Youdao', '有道'))
        this.sourceChip(LOOKUP_SOURCE_CAMBRIDGE, this.t('Cambridge', '剑桥'))
        this.sourceChip(LOOKUP_SOURCE_CUSTOM, this.t('Custom', '自定义'))
      }
      .width('100%')
      Text(this.sourceHint())
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
      if (this.lookupSource === LOOKUP_SOURCE_CUSTOM) {
        TextInput({ placeholder: DEFAULT_LOOKUP_URL, text: this.lookupUrl })
          .constraintSize({ minHeight: 44 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.lookupUrl = value;
            this.lookupSaved = false;
            this.lookupError = lookupUrlError(value, this.lookupHosts);
          })
        TextInput({ placeholder: this.t('Own domains, comma separated', '自建域名，逗号分隔'),
          text: this.lookupHosts })
          .constraintSize({ minHeight: 44 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.lookupHosts = value;
            this.lookupSaved = false;
            this.lookupError = lookupUrlError(this.lookupUrl, value);
          })
      }
      if (this.lookupError.length > 0) {
        Text(this.lookupError === 'chars'
          ? this.t('The address contains unsupported characters (backslash or spaces).',
            '地址包含不支持的字符（反斜杠或空格）。')
          : (this.lookupError === 'scheme'
            ? this.t('Only https URLs are allowed.', '只允许 https 地址。')
            : this.t('Only https URLs on the allowlist are allowed. Register your own domain in the field above first.',
              '只允许白名单内的 https 地址，自建域名请先在上方的输入框登记。')))
          .fontSize(11)
          .fontColor(Palette.danger)
          .width('100%')
      }
      if (this.lookupSaved) {
        Text(this.t('Lookup settings saved', '查词设置已保存'))
          .fontSize(11)
          .fontColor(Palette.primary)
          .width('100%')
      }
      AppButton({
        label: this.t('Save lookup settings', '保存查词设置'),
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => this.saveLookup()
      })
      AppButton({
        label: this.t('Add a word online', '在线添加词条'),
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => {
          this.lookupDialog.open();
        }
      })
    }
    .width('100%')
    .visibility(this.onlineAvailable() && this.section === 'lookup' ? Visibility.Visible : Visibility.None)
  }
}
