import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PreferencesStore } from '../store/PreferencesStore';
import { WidgetDataHelper, WidgetSnapshot } from '../widget/WidgetDataHelper';
import { Logger } from '../common/utils/Logger';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = this.extractFormId(want);
    const isWide: boolean = this.extractIsWideDimension(want);
    if (formId.length > 0) {
      this.registerAndRefreshForm(formId, isWide);
    }
    const initial: WidgetSnapshot = WidgetDataHelper.createDefaultSnapshot();
    initial.isWideCard = isWide;
    return formBindingData.createFormBindingData(initial);
  }

  onCastToNormalForm(formId: string): void {
    if (formId.length > 0) {
      this.pushCachedSnapshotToForm(formId);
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

  private extractIsWideDimension(want: Want): boolean {
    if (!want || !want.parameters) {
      return false;
    }
    const dim: Object | undefined = want.parameters[formInfo.FormParam.DIMENSION_KEY];
    return typeof dim === 'number' && dim === formInfo.FormDimension.Dimension_2_4;
  }

  private async registerAndRefreshForm(formId: string, isWide: boolean): Promise<void> {
    try {
      const store: PreferencesStore = PreferencesStore.getInstance();
      await store.init(this.context);
      const ids: string[] = await store.loadWidgetFormIds();
      if (!ids.includes(formId)) {
        ids.push(formId);
        await store.saveWidgetFormIds(ids);
      }
      const wideIds: string[] = await store.loadWidgetWideFormIds();
      if (isWide && !wideIds.includes(formId)) {
        wideIds.push(formId);
        await store.saveWidgetWideFormIds(wideIds);
      } else if (!isWide && wideIds.includes(formId)) {
        await store.saveWidgetWideFormIds(wideIds.filter((id: string) => id !== formId));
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
      const wideIds: string[] = await store.loadWidgetWideFormIds();
      if (wideIds.includes(formId)) {
        await store.saveWidgetWideFormIds(wideIds.filter((id: string) => id !== formId));
      }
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
      const wideIds: string[] = await store.loadWidgetWideFormIds();
      snapshot.isWideCard = wideIds.includes(formId);
      const bindingData: formBindingData.FormBindingData = formBindingData.createFormBindingData(snapshot);
      await formProvider.updateForm(formId, bindingData);
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.warn(`EntryFormAbility pushCachedSnapshotToForm failed: code=${bizErr.code}`);
    }
  }
}
