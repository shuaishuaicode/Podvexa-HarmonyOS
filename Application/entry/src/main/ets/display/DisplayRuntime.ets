// SPDX-License-Identifier: GPL-3.0-or-later
import { common } from '@kit.AbilityKit';
import { PodState } from '../model/Pods';
import { DisplaySnapshot, DisplayStore } from './DisplayStore';
import { AccountConfig } from '../account/AccountConfig';
import { PrivacyConsent } from '../account/PrivacyConsent';

export class DisplayRuntime {
  private static context?: common.UIAbilityContext;
  private static snapshot: DisplaySnapshot = new DisplaySnapshot();
  private static savedSignature: string = '';
  private static savedAt: number = 0;
  private static savedBatteryAt: number = 0;
  private static updates: Promise<void> = Promise.resolve();
  static initialize(context: common.UIAbilityContext, skinId: string): void {
    DisplayStore.shared(context, 'pod_display');
    DisplayRuntime.context = context;
    DisplayRuntime.snapshot = DisplayStore.read(context);
    DisplayRuntime.snapshot.enabled = true; DisplayRuntime.snapshot.policyVersion = AccountConfig.POLICY_VERSION;
    DisplayRuntime.snapshot.skinId = skinId;
    DisplayRuntime.flush(true);
  }
  static capture(pod: PodState, source: string): void {
    if (!PrivacyConsent.isAccepted() || !DisplayRuntime.snapshot.enabled || !pod.id) return;
    // Detach from mutable PodsService state before writing or pushing a form.
    DisplayRuntime.snapshot.pod = JSON.parse(JSON.stringify(pod)) as PodState;
    DisplayRuntime.snapshot.source = source;
    if (AppStorage.get<boolean>('popupManual') && (AppStorage.get<PodState>('popupPod')?.id === pod.id || !AppStorage.get<PodState>('popupPod')?.id)) {
      AppStorage.setOrCreate('popupPod', DisplayRuntime.snapshot.pod); AppStorage.setOrCreate('displaySource', source);
    }
    DisplayRuntime.flush();
  }
  static skin(id: string): void { DisplayRuntime.snapshot.skinId = id; DisplayRuntime.flush(true); }
  static get(): DisplaySnapshot { return JSON.parse(JSON.stringify(DisplayRuntime.snapshot)) as DisplaySnapshot; }
  static flush(force: boolean = false): void {
    if (!DisplayRuntime.context || !PrivacyConsent.isAccepted()) return;
    const now = Date.now();
    const value = DisplayRuntime.snapshot;
    const pod = value.pod;
    const signature = `${value.enabled}|${value.skinId}|${pod.id}|${pod.name}|${pod.model}|${pod.single}|${pod.left}|${pod.right}|${pod.caseBattery}|${pod.leftCharging}|${pod.rightCharging}|${pod.caseCharging}|${value.source}`;
    if (!force && signature === DisplayRuntime.savedSignature && pod.batteryAt === DisplayRuntime.savedBatteryAt) return;
    if (!force && (now - DisplayRuntime.savedAt < 5000 || (signature === DisplayRuntime.savedSignature && now - DisplayRuntime.savedAt < 30000))) return;
    try {
      DisplayStore.save(DisplayRuntime.context, value);
      const context = DisplayRuntime.context;
      const copy = DisplayRuntime.get();
      DisplayRuntime.updates = DisplayRuntime.updates.then(() => DisplayStore.updateForms(context, copy)).catch(() => {});
      DisplayRuntime.savedSignature = signature; DisplayRuntime.savedAt = now; DisplayRuntime.savedBatteryAt = pod.batteryAt;
    } catch (_) { AppStorage.setOrCreate('popupStatus', '电量卡片保存失败，请重新打开应用后重试'); }
  }
  static open(): void {
    AppStorage.setOrCreate('displayCardRequested', true);
    if (!PrivacyConsent.isAccepted() || !DisplayRuntime.context) return;
    DisplayRuntime.flush(true);
    const pod = DisplayRuntime.snapshot.pod;
    AppStorage.setOrCreate('popupPod', pod);
    AppStorage.setOrCreate('displaySource', DisplayRuntime.snapshot.source);
    AppStorage.setOrCreate('popupManual', true);
    AppStorage.setOrCreate('popupVisible', true);
    AppStorage.set('displayCardRequested', false);
  }
  static clear(): void {
    DisplayRuntime.snapshot = new DisplaySnapshot();
    if (DisplayRuntime.context) {
      const context = DisplayRuntime.context;
      DisplayStore.save(context, DisplayRuntime.snapshot);
      DisplayRuntime.updates = DisplayRuntime.updates.then(() => DisplayStore.updateForms(context, new DisplaySnapshot())).catch(() => {});
    }
    AppStorage.setOrCreate('displayCardRequested', false);
    AppStorage.setOrCreate('popupManual', false);
    AppStorage.setOrCreate('popupVisible', false);
    AppStorage.setOrCreate('popupPod', new PodState());
  }
}
