// SPDX-License-Identifier: GPL-3.0-or-later
import { common } from '@kit.AbilityKit';
import { common as bluetoothCommon, connection, partnerAgent } from '@kit.ConnectivityKit';
import { DisplayStore } from './DisplayStore';
import { PodsService } from '../services/PodsService';
import { PrivacyConsent } from '../account/PrivacyConsent';
import { PodsNotifications } from './PodsNotifications';

export class PartnerReminders {
  static supported(): boolean {
    try { return canIUse('SystemCapability.Communication.FusionConnectivity.Core') && partnerAgent.isPartnerAgentSupported(); }
    catch (_) { return false; }
  }
  static address(id: string): partnerAgent.PartnerDeviceAddress {
    // IDs returned by Bluetooth APIs are app-scoped virtual addresses.
    return { bluetoothAddress: { address: id, addressType: bluetoothCommon.BluetoothAddressType.VIRTUAL } };
  }
  static async enable(context: common.UIAbilityContext, pods: PodsService): Promise<string> {
    if (!PrivacyConsent.isAccepted()) throw new Error('请先同意隐私政策');
    if (!PartnerReminders.supported()) throw new Error('本设备暂不支持系统设备发现提醒，可使用后台监测');
    if (!pods.ready || !connection.getPairedDevices().includes(pods.selected.id)) throw new Error('请先连接已配对的 AirPods 控制通道');
    // The basic mode requires a real media/call business capability. Only opt in
    // for a device which has actually reported our existing volume controls.
    if (!pods.settings.has(0x25) && !pods.settings.has(0x26)) throw new Error('耳机尚未回报音量控制能力，暂不能注册设备发现提醒');
    DisplayStore.shared(context, 'pod_partner');
    const id = pods.selected.id;
    const name = pods.selected.name;
    await PodsNotifications.enable(context);
    if (!PrivacyConsent.isAccepted()) return '';
    if (!pods.ready || pods.selected.id !== id) throw new Error('耳机连接已变化，请重新连接后开启提醒');
    const address = PartnerReminders.address(id);
    if (!partnerAgent.isDeviceBound(address)) {
      // BR reconnect only: do not equate AirPods' rotating BLE address with the
      // paired identity. An open-lid-only wake-up is not guaranteed.
      await partnerAgent.bindDevice(address, { supportBR: true, supportBleAdvertiser: false },
        { supportMediaControl: true, supportTelephonyControl: false }, 'PodsPartnerAbility');
    }
    if (!PrivacyConsent.isAccepted()) { await partnerAgent.unbindDevice(address); return ''; }
    const prefs = DisplayStore.shared(context, 'pod_partner');
    prefs.putSync('name_' + id, name); prefs.putSync('enabled', true);
    return partnerAgent.isDeviceControlEnabled(address) ? '已开启重连发现提醒，点击系统通知查看卡片' : '已注册，请在系统的设备互联设置中允许提醒';
  }
  static async disable(context: common.Context): Promise<void> {
    const prefs = DisplayStore.shared(context, 'pod_partner');
    prefs.putSync('enabled', false);
    PodsNotifications.cancelAll();
    if (!PartnerReminders.supported()) return;
    let failed = false;
    for (const address of partnerAgent.getBoundDevices()) {
      try { await partnerAgent.unbindDevice(address); } catch (_) { failed = true; }
    }
    if (failed) throw new Error('提醒已停用，部分系统注册未移除，请检查蓝牙权限后重试');
  }
}
