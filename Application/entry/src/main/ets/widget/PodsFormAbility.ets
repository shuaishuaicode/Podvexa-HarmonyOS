// SPDX-License-Identifier: GPL-3.0-or-later
import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { a2dp, connection } from '@kit.ConnectivityKit';
import { preferences } from '@kit.ArkData';
import { DisplayStore } from '../display/DisplayStore';

export default class PodsFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = want.parameters?.[formInfo.FormParam.IDENTITY_KEY] as string;
    try { if (id) DisplayStore.rememberForm(this.context, id, true); } catch (_) {}
    this.refreshFromSystem().catch(() => {});
    return formBindingData.createFormBindingData(DisplayStore.data(DisplayStore.read(this.context)));
  }
  onUpdateForm(formId: string): void {
    try { DisplayStore.rememberForm(this.context, formId, true); } catch (_) {}
    this.refreshFromSystem().then(() => {
      formProvider.updateForm(formId, formBindingData.createFormBindingData(DisplayStore.data(DisplayStore.read(this.context)))).catch(() => {});
    }).catch(() => {});
  }
  private isCharging(state: number): boolean { return state === 1 || state === 3; }
  // The widget must still show battery when the app process is not running. A
  // form update can read the system Bluetooth battery for the connected device.
  private async refreshFromSystem(): Promise<void> {
    try {
      const snapshot = DisplayStore.read(this.context);
      if (!snapshot.enabled) return;
      let connected: string[] = [];
      try { connected = a2dp.createA2dpSrcProfile().getConnectedDevices(); } catch (_) { return; }
      if (!connected || connected.length === 0) return;
      const pod = snapshot.pod;
      let id = pod.id;
      if (!id || !connected.includes(id)) {
        // Compatibility fallback when the snapshot was a BLE broadcast identity:
        // only adopt an unambiguous single connected device.
        if (id || connected.length !== 1) return;
        id = connected[0];
        pod.id = id;
        try { pod.name = connection.getRemoteDeviceName(id) || pod.name; } catch (_) {}
        try {
          const prefs = preferences.getPreferencesSync(this.context, { name: 'podvexa' });
          const model = (prefs.getSync('model_' + id, 0) as number) || 0;
          pod.model = model; pod.single = [0x0a20, 0x1f20, 0x2d20].includes(model);
        } catch (_) {}
      }
      try {
        const info = await connection.getRemoteDeviceBatteryInfo(id);
        const left = info.leftEarBatteryLevel;
        const right = info.rightEarBatteryLevel;
        const box = info.boxBatteryLevel;
        const general = info.batteryLevel;
        if (left < 0 && right < 0 && box < 0 && general < 0) return;
        if (left >= 0 || right >= 0 || box >= 0) {
          pod.left = left >= 0 ? left : -1; pod.right = right >= 0 ? right : -1;
          pod.caseBattery = box >= 0 ? box : -1;
          pod.leftCharging = left >= 0 && this.isCharging(info.leftEarChargeState);
          pod.rightCharging = right >= 0 && this.isCharging(info.rightEarChargeState);
          pod.caseCharging = box >= 0 && this.isCharging(info.boxChargeState);
        } else {
          pod.left = general; pod.right = -1; pod.caseBattery = -1;
          pod.leftCharging = false; pod.rightCharging = false; pod.caseCharging = false;
        }
        pod.batteryAt = Date.now(); pod.seenAt = pod.batteryAt;
        snapshot.pod = pod; snapshot.source = '系统蓝牙';
        DisplayStore.save(this.context, snapshot);
        await DisplayStore.updateForms(this.context, snapshot);
      } catch (_) {}
    } catch (_) {}
  }
  onRemoveForm(formId: string): void { try { DisplayStore.rememberForm(this.context, formId, false); } catch (_) {} }
  onCastToNormalForm(formId: string): void { try { DisplayStore.rememberForm(this.context, formId, true); } catch (_) {} }
  onAcquireFormState(_want: Want): formInfo.FormState { return formInfo.FormState.READY; }
}
