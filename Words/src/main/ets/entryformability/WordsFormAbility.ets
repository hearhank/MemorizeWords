import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CardService } from '../service/CardService';

const DOMAIN = 0x0000;
const FORM_ID_KEY = 'ohos.extra.param.key.form_identity';

export default class WordsFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = WordsFormAbility.readFormId(want);
    CardService.rememberFormId(this.context, formId);
    const snapshot = CardService.readActiveSnapshot(this.context);
    const word = CardService.chooseWord(this.context, formId, snapshot, Date.now(), false);
    return formBindingData.createFormBindingData(CardService.cardData(snapshot, word));
  }

  onUpdateForm(formId: string): void {
    const snapshot = CardService.readSnapshotFor(this.context, formId);
    const word = CardService.chooseWord(this.context, formId, snapshot, Date.now(), false);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(CardService.cardData(snapshot, word)))
      .catch((error: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Failed to update form. Cause: %{public}s', error.message);
      });
  }

  onRemoveForm(formId: string): void {
    CardService.forgetFormId(this.context, formId);
  }

  onFormEvent(formId: string, message: string): void {
    // 单词卡点击：切到本轮的下一个单词
    if (!WordsFormAbility.isNextEvent(message)) {
      return;
    }
    const snapshot = CardService.readSnapshotFor(this.context, formId);
    const word = CardService.chooseWord(this.context, formId, snapshot, Date.now(), true);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(CardService.cardData(snapshot, word)))
      .catch((error: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Failed to rotate form. Cause: %{public}s', error.message);
      });
  }

  private static isNextEvent(message: string): boolean {
    try {
      const params = JSON.parse(message) as Record<string, string>;
      return params['event'] === 'next';
    } catch (error) {
      return false;
    }
  }

  private static readFormId(want: Want): string {
    const params = want.parameters;
    if (!params) {
      return '';
    }
    const value = params[FORM_ID_KEY];
    if (typeof value === 'string') {
      return value as string;
    }
    return '';
  }
}
