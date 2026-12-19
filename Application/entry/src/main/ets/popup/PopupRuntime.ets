// SPDX-License-Identifier: GPL-3.0-or-later
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { notificationManager } from '@kit.NotificationKit';
import { DisplayRuntime } from '../display/DisplayRuntime';
import { PodsNotifications } from '../display/PodsNotifications';
import { PartnerReminders } from '../display/PartnerReminders';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PrivacyConsent } from '../account/PrivacyConsent';
import { PodsService } from '../services/PodsService';
import { PodState } from '../model/Pods';
import { PopupEngine, PopupDecision } from './PopupEngine';
import { PopupSkins } from './PopupSkins';

export class PopupRuntime {
  static readonly pods: PodsService = new PodsService();
  static foreground: boolean = true;
  static backgroundRunning: boolean = false;
  private static prefs?: preferences.Preferences;
  private static context?: common.UIAbilityContext;
  private static target: PodState = new PodState();
  private static current?: PodState;
  private static engine: PopupEngine = new PopupEngine();
  private static ticker: number = -1;
  private static initialized: boolean = false;
  private static enabled: boolean = false;
  private static generation: number = 0;
  private static notifyGeneration: number = 0;
  private static busy: boolean = false;
  private static lastConnectedPopupId: string = '';
  private static lastConnectedPopupAt: number = 0;
  private static connectedCloseTimer: number = -1;
  private static connectedCloseWaits: number = 0;
  private static pendingForegroundPod?: PodState;
  private static agent?: WantAgent;
  private static readonly NOTICE_ID: number = 6601;
  static prepareStorage(): void {
    AppStorage.setOrCreate('popupSkinId', AppStorage.get<string>('popupSkinId') || PopupSkins.DEFAULT_ID);
    if (!AppStorage.has('popupVisible')) AppStorage.setOrCreate('popupVisible', false);
    if (!AppStorage.has('popupManual')) AppStorage.setOrCreate('popupManual', false);
    if (!AppStorage.has('displaySource')) AppStorage.setOrCreate('displaySource', '');
    if (!AppStorage.has('displayCardRequested')) AppStorage.setOrCreate('displayCardRequested', false);
    if (!AppStorage.has('popupPod')) AppStorage.setOrCreate('popupPod', new PodState());
    if (!AppStorage.has('popupStatus')) AppStorage.setOrCreate('popupStatus', '选择附近广播作为监测耳机');
    if (!AppStorage.has('popupTargetName')) AppStorage.setOrCreate('popupTargetName', '尚未选择');
    if (!AppStorage.has('popupBackground')) AppStorage.setOrCreate('popupBackground', false);
    if (!AppStorage.has('popupStayOpen')) AppStorage.setOrCreate('popupStayOpen', false);
  }
  static async initialize(context: common.UIAbilityContext): Promise<void> {
    PopupRuntime.prepareStorage();
    PopupRuntime.pods.onConnected = (pod: PodState): void => { PopupRuntime.connected(pod); };
    if (!PrivacyConsent.isAccepted()) return;
    PopupRuntime.context = context;
    const generation = PopupRuntime.generation;
    PopupRuntime.prefs = await preferences.getPreferences(context, { name: 'popup_settings' });
    if (!PrivacyConsent.isAccepted() || generation !== PopupRuntime.generation) return;
    AppStorage.set('popupSkinId', PopupSkins.resolve(PopupRuntime.prefs.getSync('skin', PopupSkins.DEFAULT_ID) as string).id);
    AppStorage.setOrCreate('desktopPopupEnabled', PopupRuntime.prefs.getSync('desktopPopupEnabled', false) === true);
    AppStorage.setOrCreate('popupStayOpen', PopupRuntime.prefs.getSync('popupStayOpen', false) === true);
    if (!PopupRuntime.initialized) DisplayRuntime.initialize(context, AppStorage.get<string>('popupSkinId') || PopupSkins.DEFAULT_ID);
    PopupRuntime.pods.onDisplayChange = () => {
      const selected = PopupRuntime.pods.selected;
      if (!PopupRuntime.target.id || PopupRuntime.target.id === selected.id) {
        const source = PopupRuntime.pods.devices.some((pod: PodState) => pod.id === selected.id)
          ? '蓝牙广播' : (PopupRuntime.pods.ready ? '耳机回报' : '系统蓝牙');
        DisplayRuntime.capture(selected, source);
      }
    };
    if (!PopupRuntime.initialized) {
      const target = PopupRuntime.prefs.getSync('target', '') as string;
      if (target) {
        try {
          const saved = JSON.parse(target) as PodState;
          if (typeof saved.id === 'string' && typeof saved.name === 'string' && saved.id) {
            PopupRuntime.target = saved; PopupRuntime.enabled = true; AppStorage.set('popupTargetName', saved.name); PopupRuntime.status('已恢复监测对象；后台任务尚未开启');
          }
        } catch (_) { PopupRuntime.status('监测耳机记录无效，请重新选择'); }
      }
      PopupRuntime.pods.onAdvertisement = (pod: PodState) => {
        if (!PrivacyConsent.isAccepted() || !PopupRuntime.enabled) return;
        if (pod.id === PopupRuntime.target.id) DisplayRuntime.capture(pod, '蓝牙广播');
        PopupRuntime.handle(PopupRuntime.engine.accept(pod, PopupRuntime.target.id, Date.now()));
      };
      PopupRuntime.ticker = setInterval(() => { PopupRuntime.handle(PopupRuntime.engine.tick(Date.now())); DisplayRuntime.flush(); }, 1000);
      PopupRuntime.initialized = true;
    }
    if (AppStorage.get<boolean>('displayCardRequested')) DisplayRuntime.open();
  }
  static async setSkin(id: string): Promise<void> {
    const skin = PopupSkins.resolve(id);
    if (!PopupRuntime.prefs || !PrivacyConsent.isAccepted()) throw new Error('请先同意隐私政策');
    await PopupRuntime.prefs.put('skin', skin.id); await PopupRuntime.prefs.flush(); AppStorage.set('popupSkinId', skin.id); DisplayRuntime.skin(skin.id);
  }
  static async setPopupStayOpen(enabled: boolean): Promise<void> {
    if (!PopupRuntime.prefs || !PrivacyConsent.isAccepted()) throw new Error('请先同意隐私政策');
    await PopupRuntime.prefs.put('popupStayOpen', enabled); await PopupRuntime.prefs.flush();
    AppStorage.setOrCreate('popupStayOpen', enabled);
    if (enabled) PopupRuntime.cancelConnectedClose();
  }
  static async setDesktopPopupEnabled(enabled: boolean): Promise<void> {
    if (!PopupRuntime.prefs || !PrivacyConsent.isAccepted()) throw new Error('请先同意隐私政策');
    await PopupRuntime.prefs.put('desktopPopupEnabled', enabled); await PopupRuntime.prefs.flush();
    AppStorage.setOrCreate('desktopPopupEnabled', enabled);
  }
  static async useSelected(): Promise<void> {
    const selected = PopupRuntime.pods.selected;
    const broadcast = PopupRuntime.pods.devices.find((pod: PodState) => pod.id === selected.id && !pod.single);
    if (!broadcast || !PopupRuntime.prefs) throw new Error('请先在设备页选择附近的双耳耳机广播');
    // No model/RSSI guessing: this is an explicit, local-only public BLE identity selection.
    const target = new PodState(); target.id = broadcast.id; target.name = broadcast.name; target.model = broadcast.model;
    await PopupRuntime.prefs.put('target', JSON.stringify(target)); await PopupRuntime.prefs.flush();
    PopupRuntime.hide(); PopupRuntime.engine.reset(); PopupRuntime.target = target; PopupRuntime.enabled = true;
    DisplayRuntime.capture(broadcast, '蓝牙广播'); DisplayRuntime.flush(true);
    AppStorage.set('popupTargetName', target.name); PopupRuntime.status('已选择监测耳机；重新开盖并扫描可显示弹窗');
  }
  static dismiss(): void {
    PopupRuntime.cancelConnectedClose();
    PopupRuntime.engine.dismiss(); AppStorage.set('popupManual', false); PopupRuntime.hide();
  }
  private static cancelConnectedClose(): void {
    if (PopupRuntime.connectedCloseTimer >= 0) {
      clearTimeout(PopupRuntime.connectedCloseTimer); PopupRuntime.connectedCloseTimer = -1;
    }
    PopupRuntime.connectedCloseWaits = 0;
  }
  private static batteryComplete(pod: PodState): boolean {
    if (pod.batteryAt <= 0) return false;
    if (pod.single) return pod.left >= 0;
    return pod.left >= 0 && pod.right >= 0 && pod.caseBattery >= 0;
  }
  // The A2DP "connected" event can arrive before the system battery read has
  // the case value. Wait for the current connection's full battery picture
  // (up to 10s), then start the usual 3-second close countdown.
  private static armConnectedClose(): void {
    if (PopupRuntime.connectedCloseTimer >= 0) {
      clearTimeout(PopupRuntime.connectedCloseTimer); PopupRuntime.connectedCloseTimer = -1;
    }
    const current = DisplayRuntime.get().pod;
    if (current.id === PopupRuntime.lastConnectedPopupId && PopupRuntime.batteryComplete(current)) {
      PopupRuntime.connectedCloseWaits = 0;
      PopupRuntime.connectedCloseTimer = setTimeout(() => { PopupRuntime.dismiss(); }, 3000);
      return;
    }
    PopupRuntime.connectedCloseWaits++;
    if (PopupRuntime.connectedCloseWaits > 20) {
      PopupRuntime.connectedCloseWaits = 0;
      PopupRuntime.connectedCloseTimer = setTimeout(() => { PopupRuntime.dismiss(); }, 3000);
      return;
    }
    PopupRuntime.connectedCloseTimer = setTimeout(() => { PopupRuntime.armConnectedClose(); }, 500);
  }
  static connected(pod: PodState): void {
    if (!PrivacyConsent.isAccepted() || !pod.id) return;
    if (!PopupRuntime.foreground) {
      // Smart Life can launch us because Bluetooth connected. In that case the
      // connection callback arrives before onForeground; keep it for the
      // desktop shell after returning to the foreground.
      if (AppStorage.get<boolean>('desktopPopupEnabled')) PopupRuntime.pendingForegroundPod = pod;
      return;
    }
    PopupRuntime.pendingForegroundPod = undefined;
    const now = Date.now();
    if (PopupRuntime.lastConnectedPopupId === pod.id && now - PopupRuntime.lastConnectedPopupAt < 5000) return;
    PopupRuntime.lastConnectedPopupId = pod.id; PopupRuntime.lastConnectedPopupAt = now;
    DisplayRuntime.capture(pod, '耳机连接');
    DisplayRuntime.open();
    PopupRuntime.cancelConnectedClose();
    PopupRuntime.connectedCloseWaits = 0;
    if (!AppStorage.get<boolean>('popupStayOpen')) PopupRuntime.armConnectedClose();
  }
  private static hide(): void {
    if (!AppStorage.get<boolean>('popupManual')) AppStorage.set('popupVisible', false);
  }
  private static handle(decision: PopupDecision): void {
    if (decision.action === 'hide') { PopupRuntime.hide(); return; }
    if (!decision.pod || decision.action === 'none') return;
    PopupRuntime.current = decision.pod;
    if (!AppStorage.get<boolean>('popupManual')) {
      AppStorage.setOrCreate('popupPod', decision.pod); AppStorage.setOrCreate('displaySource', '蓝牙广播');
    }
    if (decision.action === 'show') {
      AppStorage.set('popupVisible', true);
      if (!PopupRuntime.foreground && PopupRuntime.backgroundRunning) PopupRuntime.notify(decision.pod);
    }
  }
  private static async notify(pod: PodState): Promise<void> {
    const token = ++PopupRuntime.notifyGeneration;
    const context = PopupRuntime.context;
    if (!context) return;
    try {
      DisplayRuntime.flush(true);
      await PodsNotifications.publish(context, DisplayRuntime.get(), true, pod.name,
        () => token === PopupRuntime.notifyGeneration && PrivacyConsent.isAccepted() && PopupRuntime.backgroundRunning && Date.now() - pod.seenAt >= 0 && Date.now() - pod.seenAt <= 4000);
    } catch (error) { PopupRuntime.status(`开盖通知未发送（${(error as BusinessError).code || '通知不可用'}）`); }
  }
  private static async notificationAgent(): Promise<WantAgent> {
    if (!PopupRuntime.agent) PopupRuntime.agent = await wantAgent.getWantAgent({
      wants: [{ bundleName: 'com.hz.fuyu.pod.vexa', abilityName: 'EntryAbility', parameters: { showPopup: true } }],
      operationType: wantAgent.OperationType.START_ABILITY, requestCode: 6601,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    return PopupRuntime.agent;
  }
  static showCurrent(): void { PopupRuntime.cancelConnectedClose(); DisplayRuntime.open(); }
  static resumeForDisplay(): void {
    const context = PopupRuntime.context;
    if (!context || !PrivacyConsent.isAccepted()) return;
    PopupRuntime.pods.startScan(context).catch(() => {});
  }
  static async enablePartner(): Promise<void> {
    if (!PopupRuntime.context) throw new Error('请先打开应用');
    PopupRuntime.status(await PartnerReminders.enable(PopupRuntime.context, PopupRuntime.pods));
  }
  static async disablePartner(): Promise<void> {
    if (PopupRuntime.context) await PartnerReminders.disable(PopupRuntime.context);
    PopupRuntime.status('系统设备发现提醒已关闭');
  }
  static async revokeDisplays(): Promise<void> {
    PopupRuntime.notifyGeneration++; PopupRuntime.target = new PodState(); PopupRuntime.current = undefined; PopupRuntime.enabled = false;
    PopupRuntime.lastConnectedPopupId = ''; PopupRuntime.lastConnectedPopupAt = 0;
    PopupRuntime.cancelConnectedClose();
    PodsNotifications.cancelAll(); DisplayRuntime.clear();
    AppStorage.setOrCreate('popupTargetName', '尚未选择');
    if (PopupRuntime.context) {
      await PopupRuntime.prefs?.delete('target'); await PopupRuntime.prefs?.put('desktopPopupEnabled', false);
      await PopupRuntime.prefs?.flush();
      AppStorage.setOrCreate('desktopPopupEnabled', false);
      await PartnerReminders.disable(PopupRuntime.context);
    }
  }
  static setForeground(foreground: boolean): void {
    if (!foreground) DisplayRuntime.flush(true);
    PopupRuntime.foreground = foreground;
    if (foreground && PopupRuntime.pendingForegroundPod) {
      const pending = PopupRuntime.pendingForegroundPod; PopupRuntime.pendingForegroundPod = undefined;
      if (AppStorage.get<boolean>('desktopPopupEnabled')) PopupRuntime.connected(pending);
    }
    if (!foreground && !PopupRuntime.backgroundRunning) { PopupRuntime.pods.stopScan(); PopupRuntime.pods.disconnect(); }
  }
  private static cancelCallback = (_info: backgroundTaskManager.ContinuousTaskCancelInfo): void => {
    PopupRuntime.generation++; PopupRuntime.backgroundRunning = false; AppStorage.set('popupBackground', false);
    PopupRuntime.pods.endPersistentScan(); PopupRuntime.removeTaskListeners(); PopupRuntime.dismiss();
    if (!PopupRuntime.foreground) { PopupRuntime.pods.disconnect(); PopupRuntime.pods.onChange(); }
    PopupRuntime.status('后台任务已被系统停止；打开应用后可重新开启');
  };
  private static suspendCallback = (_info: backgroundTaskManager.ContinuousTaskSuspendInfo): void => {
    PopupRuntime.status('蓝牙后台任务已暂停，等待连接恢复；系统可在最多约十分钟后终止');
  };
  private static activeCallback = (_info: backgroundTaskManager.ContinuousTaskActiveInfo): void => {
    if (PopupRuntime.backgroundRunning) PopupRuntime.status('后台蓝牙监测运行中；应用后台时使用系统通知');
  };
  static async startBackground(): Promise<void> {
    if (PopupRuntime.busy || PopupRuntime.backgroundRunning) return;
    const context = PopupRuntime.context;
    if (!context || !PrivacyConsent.isAccepted()) throw new Error('请先同意隐私政策');
    if (!PopupRuntime.target.id) throw new Error('请先选择监测耳机');
    if (!PopupRuntime.pods.ready) throw new Error('后台蓝牙任务需要有效连接，请先从已配对列表连接耳机');
    PopupRuntime.busy = true; const generation = PopupRuntime.generation;
    try {
      await PodsNotifications.enable(context);
      if (generation !== PopupRuntime.generation || !PrivacyConsent.isAccepted()) return;
      if (!PopupRuntime.pods.ready) throw new Error('蓝牙连接已断开，请重新连接耳机');
      backgroundTaskManager.on('continuousTaskCancel', PopupRuntime.cancelCallback);
      backgroundTaskManager.on('continuousTaskSuspend', PopupRuntime.suspendCallback);
      backgroundTaskManager.on('continuousTaskActive', PopupRuntime.activeCallback);
      await backgroundTaskManager.startBackgroundRunning(context, backgroundTaskManager.BackgroundMode.BLUETOOTH_INTERACTION, await PopupRuntime.notificationAgent());
      if (generation !== PopupRuntime.generation || !PrivacyConsent.isAccepted()) {
        await backgroundTaskManager.stopBackgroundRunning(context); return;
      }
      PopupRuntime.backgroundRunning = true;
      await PopupRuntime.pods.startPersistentScan(context);
      if (generation !== PopupRuntime.generation || !PopupRuntime.backgroundRunning) { PopupRuntime.pods.endPersistentScan(); throw new Error('系统已终止后台任务'); }
      PopupRuntime.enabled = true; AppStorage.set('popupBackground', true); PopupRuntime.status('后台蓝牙监测运行中；应用后台时使用系统通知');
    } catch (error) {
      await PopupRuntime.stopBackground();
      throw new Error(`后台监测未开启：${(error as Error).message || (error as BusinessError).code}`);
    } finally { PopupRuntime.busy = false; }
  }
  static async stopBackground(): Promise<void> {
    PopupRuntime.generation++; PopupRuntime.notifyGeneration++;
    const wasRunning = PopupRuntime.backgroundRunning;
    PopupRuntime.backgroundRunning = false; AppStorage.set('popupBackground', false); PopupRuntime.pods.endPersistentScan();
    PopupRuntime.removeTaskListeners();
    if (wasRunning && PopupRuntime.context) { try { await backgroundTaskManager.stopBackgroundRunning(PopupRuntime.context); } catch (_) {} }
    PopupRuntime.dismiss(); notificationManager.cancel(PopupRuntime.NOTICE_ID).catch(() => {}); PopupRuntime.status('后台监测已停止');
  }
  static async stopDiscovery(): Promise<void> {
    if (PopupRuntime.backgroundRunning || PopupRuntime.busy) await PopupRuntime.stopBackground();
    PopupRuntime.pods.stopScan(true); PopupRuntime.pods.message = '扫描已停止'; PopupRuntime.pods.onChange();
  }
  private static removeTaskListeners(): void {
    try {
      backgroundTaskManager.off('continuousTaskCancel', PopupRuntime.cancelCallback);
      backgroundTaskManager.off('continuousTaskSuspend', PopupRuntime.suspendCallback);
      backgroundTaskManager.off('continuousTaskActive', PopupRuntime.activeCallback);
    } catch (_) {}
  }
  static shutdown(): void {
    DisplayRuntime.flush(true);
    PopupRuntime.stopBackground().catch(() => {}); PopupRuntime.enabled = false; PopupRuntime.engine.reset();
    PopupRuntime.lastConnectedPopupId = ''; PopupRuntime.lastConnectedPopupAt = 0;
    PopupRuntime.cancelConnectedClose();
    if (PopupRuntime.ticker >= 0) clearInterval(PopupRuntime.ticker); PopupRuntime.ticker = -1;
    PopupRuntime.pods.dispose(); PopupRuntime.pods.onDisplayChange = () => {}; PopupRuntime.pods.onConnected = () => {};
    PopupRuntime.initialized = false; PopupRuntime.context = undefined;
  }
  private static status(message: string): void { AppStorage.setOrCreate('popupStatus', message); }
}
