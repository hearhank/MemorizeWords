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
    return formBindingData.createFormBindingData(CardService.cardData(snapshot));
  }

  onUpdateForm(formId: string): void {
    const snapshot = CardService.readSnapshotFor(this.context, formId);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(CardService.cardData(snapshot)))
      .catch((error: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Failed to update form. Cause: %{public}s', error.message);
      });
  }

  onRemoveForm(formId: string): void {
    CardService.forgetFormId(this.context, formId);
  }

  onFormEvent(formId: string, message: string): void {
    // 点击由卡片内的 router 动作处理，这里不需要额外逻辑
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
