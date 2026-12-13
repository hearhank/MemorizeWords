import { AppStore } from '../data/AppStore';
import { DEFAULT_LOOKUP_URL, lookupUrlError } from '../logic/DictionaryLookup';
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

  @State lookupUrl: string = '';
  @State lookupHosts: string = '';
  // '' / 'scheme' / 'chars' / 'host'，用于设置页即时校验
  @State lookupError: string = '';
  @State lookupSaved: boolean = false;
  // 在线查词是否可用：整个分区（连同入口）都由它决定
  private readonly online: boolean = OnlineLookup.available();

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
    this.lookupUrl = settings.lookupUrl;
    this.lookupHosts = settings.lookupHosts;
    this.lookupError = lookupUrlError(settings.lookupUrl, settings.lookupHosts);
  }

  private t(en: string, zhText: string): string {
    return tr(this.store, en, zhText);
  }

  private saveLookupUrl(): void {
    const next = this.store.settings();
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
    this.lookupSaved = true;
    this.store.updateSettings(next).then(() => {
      this.onChange();
    });
  }

  build() {
    Column({ space: 10 }) {
      SectionTitle({ title: this.t('Online word lookup', '在线查词') })
      Text(this.t('Use {word} as the placeholder in the lookup URL. JSON dictionaries such as Youdao work best.',
        '查词地址用 {word} 作为占位符，推荐使用有道等 JSON 词典接口。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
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
        Text(this.t('Lookup URL saved', '查词地址已保存'))
          .fontSize(11)
          .fontColor(Palette.primary)
          .width('100%')
      }
      AppButton({
        label: this.t('Save lookup URL', '保存查词地址'),
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => this.saveLookupUrl()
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
    .visibility(this.online && this.section === 'lookup' ? Visibility.Visible : Visibility.None)
  }
}
