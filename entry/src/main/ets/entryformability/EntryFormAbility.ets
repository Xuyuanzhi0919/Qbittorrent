import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PreferencesStore } from '../store/PreferencesStore';
import { WidgetDataHelper, WidgetSnapshot } from '../widget/WidgetDataHelper';
import { Logger } from '../common/utils/Logger';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = this.extractFormId(want);
    if (formId.length > 0) {
      this.registerAndRefreshForm(formId);
    }
    return formBindingData.createFormBindingData(WidgetDataHelper.createDefaultSnapshot());
  }

  onCastToNormalForm(formId: string): void {
    if (formId.length > 0) {
      this.registerAndRefreshForm(formId);
    }
  }

  onUpdateForm(formId: string): void {
    this.pushCachedSnapshotToForm(formId);
  }

  onFormEvent(formId: string, _message: string): void {
    this.pushCachedSnapshotToForm(formId);
  }

  onRemoveForm(formId: string): void {
    this.unregisterForm(formId);
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }

  private extractFormId(want: Want): string {
    if (!want || !want.parameters) {
      return '';
    }
    const raw: Object | undefined = want.parameters[formInfo.FormParam.IDENTITY_KEY];
    return typeof raw === 'string' ? raw : '';
  }

  private async registerAndRefreshForm(formId: string): Promise<void> {
    try {
      const store: PreferencesStore = PreferencesStore.getInstance();
      await store.init(this.context);
      const ids: string[] = await store.loadWidgetFormIds();
      if (!ids.includes(formId)) {
        ids.push(formId);
        await store.saveWidgetFormIds(ids);
      }
      await this.pushCachedSnapshotToForm(formId);
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.warn(`EntryFormAbility registerAndRefreshForm failed: code=${bizErr.code}`);
    }
  }

  private async unregisterForm(formId: string): Promise<void> {
    try {
      const store: PreferencesStore = PreferencesStore.getInstance();
      await store.init(this.context);
      const ids: string[] = await store.loadWidgetFormIds();
      const next: string[] = ids.filter((id: string) => id !== formId);
      await store.saveWidgetFormIds(next);
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.warn(`EntryFormAbility unregisterForm failed: code=${bizErr.code}`);
    }
  }

  private async pushCachedSnapshotToForm(formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    try {
      const store: PreferencesStore = PreferencesStore.getInstance();
      await store.init(this.context);
      const raw: string = await store.loadWidgetSnapshot();
      const snapshot: WidgetSnapshot = WidgetDataHelper.parseSnapshot(raw);
      const bindingData: formBindingData.FormBindingData = formBindingData.createFormBindingData(snapshot);
      await formProvider.updateForm(formId, bindingData);
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.warn(`EntryFormAbility pushCachedSnapshotToForm failed: code=${bizErr.code}`);
    }
  }
}
