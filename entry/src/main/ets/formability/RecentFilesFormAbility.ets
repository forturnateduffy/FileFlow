import FormExtensionAbility from '@ohos.app.form.FormExtensionAbility';
import formBindingData from '@ohos.app.form.formBindingData';
import formProvider from '@ohos.app.form.formProvider';
import formInfo from '@ohos.app.form.formInfo';
import Want from '@ohos.app.ability.Want';
import { BusinessError } from '@ohos.base';
import { RecentFile } from '../core/CoreTypes';
import { PreferencesService } from '../services/PreferencesService';

function shortenName(name: string): string {
  if (name.length <= 18) {
    return name;
  }
  return name.substring(0, 17) + '…';
}

/**
 * Service-card provider. The card reads only local recent-file metadata from
 * the app's preferences file; it never needs a network connection or an
 * account. The system refreshes the card on its configured update cycle.
 */
export default class RecentFilesFormAbility extends FormExtensionAbility {
  private buildCardData(): Record<string, string> {
    const recents: RecentFile[] = PreferencesService.getRecents();
    const data: Record<string, string> = {
      'title': 'FileFlow 最近文件',
      'line1': recents.length > 0 ? shortenName(recents[0].name) : '暂无访问记录',
      'line2': recents.length > 1 ? shortenName(recents[1].name) : '',
      'line3': recents.length > 2 ? shortenName(recents[2].name) : '',
      'footer': recents.length > 0
        ? '共 ' + recents.length.toString() + ' 条记录 · 点按查看'
        : '点按打开 FileFlow'
    };
    return data;
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    PreferencesService.init(this.context);
    return formBindingData.createFormBindingData(this.buildCardData());
  }

  onUpdateForm(formId: string): void {
    PreferencesService.init(this.context);
    const data = formBindingData.createFormBindingData(this.buildCardData());
    formProvider.updateForm(formId, data).catch((error: BusinessError) => {
      // The card will be refreshed again on the next system update cycle.
    });
  }

  onRemoveForm(formId: string): void {
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
