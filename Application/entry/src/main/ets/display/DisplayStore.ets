// SPDX-License-Identifier: GPL-3.0-or-later
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { PodState } from '../model/Pods';
import { PopupSkins } from '../popup/PopupSkins';
import { AccountConfig } from '../account/AccountConfig';

export class DisplaySnapshot {
  enabled: boolean = false;
  policyVersion: number = 0;
  skinId: string = PopupSkins.DEFAULT_ID;
  pod: PodState = new PodState();
  source: string = '';
}

export class WidgetData {
  name: string = '我的 AirPods';
  skinId: string = PopupSkins.DEFAULT_ID;
  left: string = '—';
  right: string = '—';
  caseBattery: string = '—';
  single: boolean = false;
  model: number = 0;
  syncText: string = '打开 Podvexa，同意隐私政策后使用';
  source: string = '尚未同步';
}

export function batteryText(level: number, charging: boolean = false): string {
  return Number.isFinite(level) && level >= 0 && level <= 100 ? `${charging ? 'ϟ ' : ''}${level}%` : '—';
}

export function syncTime(time: number): string {
  if (!Number.isFinite(time) || time <= 0) return '尚未同步';
  const date = new Date(time);
  return `上次同步 ${date.getMonth() + 1}/${date.getDate()} ${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`;
}

// Cross-process data uses GSKV (API 18+), not the single-process XML
// preferences used by older account settings. Snapshot writes are one atomic key.
export class DisplayStore {
  static shared(context: common.Context, name: string): preferences.Preferences {
    if (!preferences.isStorageTypeSupported(preferences.StorageType.GSKV)) throw new Error('本设备不支持卡片共享存储');
    return preferences.getPreferencesSync(context, { name: name + '_gskv_v1', storageType: preferences.StorageType.GSKV });
  }
  static consented(context: common.Context): boolean { return DisplayStore.read(context).enabled; }
  static read(context: common.Context): DisplaySnapshot {
    const empty = new DisplaySnapshot();
    try {
      const text = DisplayStore.shared(context, 'pod_display').getSync('snapshot', '') as string;
      if (!text) return empty;
      const saved = JSON.parse(text) as DisplaySnapshot;
      if (saved.enabled !== true || saved.policyVersion !== AccountConfig.POLICY_VERSION || !saved.pod || typeof saved.pod.id !== 'string' || typeof saved.pod.name !== 'string') return empty;
      saved.skinId = PopupSkins.resolve(saved.skinId).id;
      return saved;
    } catch (_) { return empty; }
  }
  static save(context: common.Context, snapshot: DisplaySnapshot): void {
    const prefs = DisplayStore.shared(context, 'pod_display');
    prefs.putSync('snapshot', JSON.stringify(snapshot));
  }
  static data(snapshot: DisplaySnapshot): WidgetData {
    const data = new WidgetData();
    if (!snapshot.enabled) return data;
    const pod = snapshot.pod;
    data.name = pod.id ? pod.name : '我的 AirPods';
    data.skinId = PopupSkins.resolve(snapshot.skinId).id;
    data.model = pod.model; data.single = pod.single;
    data.left = batteryText(pod.left, pod.leftCharging);
    data.right = batteryText(pod.right, pod.rightCharging);
    data.caseBattery = batteryText(pod.caseBattery, pod.caseCharging);
    data.syncText = pod.batteryAt > 0 ? syncTime(pod.batteryAt) : '打开应用，选择耳机并扫描';
    data.source = pod.batteryAt > 0 ? `最近记录 · ${snapshot.source}` : '尚未同步';
    return data;
  }
  static formIds(context: common.Context): string[] {
    try {
      const ids = JSON.parse(DisplayStore.shared(context, 'pod_forms').getSync('ids', '[]') as string) as string[];
      return ids.filter((id: string) => typeof id === 'string' && /^\d+$/.test(id));
    } catch (_) { return []; }
  }
  static rememberForm(context: common.Context, id: string, add: boolean): void {
    if (!/^\d+$/.test(id)) return;
    const ids = DisplayStore.formIds(context).filter((item: string) => item !== id);
    if (add) ids.push(id);
    const prefs = DisplayStore.shared(context, 'pod_forms');
    prefs.putSync('ids', JSON.stringify(ids));
  }
  static async updateForms(context: common.Context, snapshot: DisplaySnapshot): Promise<void> {
    const data = formBindingData.createFormBindingData(DisplayStore.data(snapshot));
    const ids = DisplayStore.formIds(context);
    // A failed/removed instance must not prevent the remaining widgets updating.
    for (const id of ids) {
      try { await formProvider.updateForm(id, data); } catch (_) {}
    }
  }
}
