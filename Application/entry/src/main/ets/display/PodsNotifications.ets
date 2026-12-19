// SPDX-License-Identifier: GPL-3.0-or-later
import { common, wantAgent } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { batteryText, DisplaySnapshot, DisplayStore, syncTime } from './DisplayStore';

export class PodsNotifications {
  private static pending: Promise<void> = Promise.resolve();
  static readonly OPEN_ID: number = 6601;
  static readonly DISCOVERED_ID: number = 6602;
  static async enable(context: common.UIAbilityContext): Promise<void> {
    if (!await notificationManager.isNotificationEnabled()) await notificationManager.requestEnableNotification(context);
    if (!await notificationManager.isNotificationEnabled()) throw new Error('请在系统设置中允许 Podvexa 通知');
  }
  static async publish(context: common.Context, snapshot: DisplaySnapshot, opened: boolean,
    deviceName: string, stillValid: () => boolean = () => true): Promise<boolean> {
    const result = PodsNotifications.pending.then(() => PodsNotifications.publishNow(context, snapshot, opened, deviceName, stillValid));
    PodsNotifications.pending = result.then(() => {}, () => {});
    return result;
  }
  private static async publishNow(context: common.Context, snapshot: DisplaySnapshot, opened: boolean,
    deviceName: string, stillValid: () => boolean): Promise<boolean> {
    if (!DisplayStore.consented(context) || !await notificationManager.isNotificationEnabled() || !stillValid()) return false;
    const agent = await wantAgent.getWantAgent({
      wants: [{ bundleName: 'com.hz.fuyu.pod.vexa', abilityName: 'EntryAbility', parameters: { showPopup: true, displayEntry: 'notification' } }],
      operationType: wantAgent.OperationType.START_ABILITY, requestCode: opened ? 6601 : 6602,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    if (!DisplayStore.consented(context) || !stillValid()) return false;
    const pod = snapshot.pod;
    // Discovery is not proof of an open lid or a live AACP connection.
    let text = '点击打开 Podvexa 查看耳机状态';
    if (opened && snapshot.enabled && pod.batteryAt > 0) {
      text = pod.single ? `耳机 ${batteryText(pod.left)}` : `左耳 ${batteryText(pod.left)} · 右耳 ${batteryText(pod.right)} · 盒 ${batteryText(pod.caseBattery)}`;
    }
    await notificationManager.publish({
      id: opened ? PodsNotifications.OPEN_ID : PodsNotifications.DISCOVERED_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      content: { notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: opened ? `${deviceName} 已开盖` : `发现 ${deviceName}`, text: text,
          additionalText: opened ? `${syncTime(pod.batteryAt)} · 点按查看` : 'Podvexa · 设备发现提醒' } },
      wantAgent: agent, autoDeletedTime: Date.now() + 60000
    });
    if (!stillValid() || !DisplayStore.consented(context)) {
      await notificationManager.cancel(opened ? PodsNotifications.OPEN_ID : PodsNotifications.DISCOVERED_ID); return false;
    }
    return true;
  }
  static cancelAll(): void {
    notificationManager.cancel(PodsNotifications.OPEN_ID).catch(() => {});
    notificationManager.cancel(PodsNotifications.DISCOVERED_ID).catch(() => {});
  }
}
