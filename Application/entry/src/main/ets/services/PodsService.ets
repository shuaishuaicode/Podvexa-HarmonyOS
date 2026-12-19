// SPDX-License-Identifier: GPL-3.0-or-later
import { hilog } from '@kit.PerformanceAnalysisKit';
import baseProfile from '@ohos.bluetooth.baseProfile';
import { PrivacyConsent } from '../account/PrivacyConsent';
import { access, a2dp, ble, connection, socket } from '@kit.ConnectivityKit';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { PodState, PairedPod, modelFromNumber, hasAnc, hasAdaptive } from '../model/Pods';
import { Continuity } from '../protocol/Continuity';
import { Aacp, AacpEvent, AacpStream } from '../protocol/Aacp';

export class PodsService {
  onChange: () => void = () => {};
  onDisplayChange: () => void = () => {};
  private changed(): void { this.onDisplayChange(); this.onChange(); }
  onAdvertisement: (pod: PodState) => void = () => {};
  onConnected: (pod: PodState) => void = () => {};
  private scanReports: number = 0;
  private autoAttempted: boolean = false;
  private pendingSocketToken: number = -1;
  private batterySubscribed: boolean = false;
  private batteryCallback = (_info: connection.BatteryInfo): void => {
    // batteryChange has no device id. Refresh the connected set first so a
    // disconnect can never be mistaken for a valid all-zero battery report.
    this.refreshPaired();
    this.changed();
  };
  private audioProfile?: a2dp.A2dpSourceProfile;
  private uiContext?: common.UIAbilityContext;
  private audioCallback = (event: baseProfile.StateChangeParam): void => {
    if (!this.uiContext || !PrivacyConsent.isAccepted()) return;
    this.refreshPaired();
    this.changed();
    if (event.state !== 2) return;
    if (this.selected.source === 'paired' && this.selected.id === event.deviceId) this.onConnected(this.selected);
    if (this.pendingSocketToken >= 0 || this.ready) return;
    this.connecting = false;
    this.autoAttempted = false; this.resumeDiscovery(this.uiContext).catch(() => {});
  };
  private persistentScan: boolean = false;
  devices: PodState[] = [];
  paired: PairedPod[] = [];
  selected: PodState = new PodState();
  scanning: boolean = false;
  connecting: boolean = false;
  ready: boolean = false;
  phase: string = 'idle';
  diagnostics: string[] = [];
  private fallbackBroadcast?: PodState;
  private trace(message: string): void {
    const line = new Date().toISOString() + ' ' + message;
    this.diagnostics.push(line); this.diagnostics = this.diagnostics.slice(-60);
    try { hilog.info(0x0000, 'PodsService', '%{public}s', message); } catch (_) {}
  }
  private write(packet: Uint8Array, label: string): void {
    this.trace('TX ' + label + ' bytes=' + packet.length);
    socket.sppWrite(this.socketId, packet.buffer);
  }
  message: string = '打开耳机盒，开始发现附近的 AirPods';
  pending: number = -1;
  // Values are set only by earphone reports, never by UI taps.
  settings: Map<number, number> = new Map<number, number>();
  private prefs?: preferences.Preferences;
  private socketId: number = -1;
  private generation: number = 0;
  private scanGeneration: number = 0;
  private lifecycleGeneration: number = 0;
  private scanTimer: number = -1;
  private connectTimer: number = -1;
  private commandTimer: number = -1;
  private healthTimer: number = -1;
  private expected: number = -1;
  private initialized: boolean = false;
  private stream: AacpStream = new AacpStream();
  private readCallback?: (data: ArrayBuffer) => void;
  private scanCallback?: (results: ble.ScanResult[]) => void;
  private processAdvertisements(results: ble.ScanResult[]): void {
    results.forEach((result: ble.ScanResult) => {
      this.scanReports++;
      if (this.scanReports === 1 || this.scanReports % 100 === 0) this.trace('SCAN reports=' + this.scanReports);
      const pod = Continuity.decodeAdvertisement(new Uint8Array(result.data), result.deviceId, result.rssi);
      if (!pod) return;
      this.trace('BLE model=' + pod.model.toString(16) + ' battery=' + pod.left + '/' + pod.right + '/' + pod.caseBattery);
      this.onAdvertisement(pod);
      const index = this.devices.findIndex((item: PodState) => item.id === pod.id);
      if (index >= 0) this.devices[index] = pod; else this.devices.push(pod);
      this.devices = this.devices.filter((item: PodState) => Date.now() - item.seenAt < 60000)
        .sort((a: PodState, b: PodState) => b.rssi - a.rssi).slice(0, 30);
      // Never bind a randomized BLE identity to a paired classic address by model/RSSI.
      if (this.selected.id === pod.id && !this.ready) this.selected = pod;
    });
    this.changed();
  }
  private stateCallback = (state: access.BluetoothState): void => {
    if (state !== access.BluetoothState.STATE_ON) {
      this.pendingSocketToken = -1; this.autoAttempted = false;
      this.endPersistentScan(); this.disconnect(); this.message = '蓝牙已关闭，请在系统设置中打开蓝牙';
      this.changed();
    }
  };
  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (!PrivacyConsent.isAccepted()) return;
    const token = this.lifecycleGeneration;
    const prefs = await preferences.getPreferences(context, { name: 'podvexa' });
    if (!PrivacyConsent.isAccepted() || token !== this.lifecycleGeneration) return;
    this.prefs = prefs;
    if (!this.initialized) {
      access.on('stateChange', this.stateCallback);
      this.initialized = true; this.uiContext = context;
      try { this.audioProfile = a2dp.createA2dpSrcProfile(); this.audioProfile.on('connectionStateChange', this.audioCallback); } catch (_) {}
    }
  }
  async resumeDiscovery(context: common.UIAbilityContext): Promise<void> {
    if (!PrivacyConsent.isAccepted() || this.autoAttempted) return;
    this.autoAttempted = true;
    await this.startScan(context);
    if (!PrivacyConsent.isAccepted() || !this.scanning || this.ready || this.connecting) return;
    const last = this.prefs?.getSync('last_control_device', '') as string;
    const candidates = this.paired.filter((item: PairedPod) => item.connected && (item.id === last || /airpods/i.test(item.name)));
    const target = candidates.find((item: PairedPod) => item.id === last) || (candidates.length === 1 ? candidates[0] : undefined);
    if (target) await this.connect(context, target);
  }
  async authorize(context: common.UIAbilityContext, current: () => boolean = () => true): Promise<boolean> {
    if (!PrivacyConsent.isAccepted()) { this.message = '请先同意隐私政策'; this.changed(); return false; }
    const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.ACCESS_BLUETOOTH']);
    if (!PrivacyConsent.isAccepted() || !current()) return false;
    if (result.authResults.some((value: number) => value !== 0)) {
      this.message = '需要蓝牙权限，请到系统设置中允许 Podvexa 访问蓝牙'; this.changed(); return false;
    }
    if (access.getState() !== access.BluetoothState.STATE_ON) {
      this.message = '请先在系统设置中打开蓝牙'; this.changed(); return false;
    }
    this.subscribeSystemBattery();
    return true;
  }
  async startScan(context: common.UIAbilityContext): Promise<void> {
    if (this.scanning) return;
    const token = ++this.scanGeneration;
    try {
      if (!await this.authorize(context, () => token === this.scanGeneration) || token !== this.scanGeneration || this.scanning) return;
      this.refreshPaired();
      this.scanCallback = (results: ble.ScanResult[]): void => {
        if (token === this.scanGeneration && this.scanning && PrivacyConsent.isAccepted()) this.processAdvertisements(results);
      };
      ble.on('BLEDeviceFind', this.scanCallback);
      ble.startBLEScan([{ manufactureId: 0x004c }], { interval: 0, dutyMode: ble.ScanDuty.SCAN_MODE_LOW_LATENCY });
      this.scanning = true;
      if (this.phase === 'idle') this.message = '正在扫描，保持耳机盒打开；扫描将在 30 秒后停止';
      if (!this.persistentScan) this.scanTimer = setTimeout(() => {
        if (token !== this.scanGeneration) return;
        this.stopScan(); if (this.phase === 'idle') this.message = '扫描结束，可以选择设备或重新扫描'; this.changed();
      }, 30000);
    } catch (error) {
      if (token !== this.scanGeneration) return;
      this.stopScan(); this.fail('扫描失败', error as BusinessError);
    }
    this.changed();
  }
  async startPersistentScan(context: common.UIAbilityContext): Promise<void> {
    this.persistentScan = true;
    if (this.scanTimer >= 0) clearTimeout(this.scanTimer);
    this.scanTimer = -1;
    await this.startScan(context);
    if (!this.scanning) { this.persistentScan = false; throw new Error('扫描未启动，请检查蓝牙权限与开关'); }
  }
  endPersistentScan(): void { this.persistentScan = false; this.stopScan(true); }
  stopScan(force: boolean = false): void {
    if (this.persistentScan && !force) return;
    this.scanGeneration++;
    if (this.scanTimer >= 0) clearTimeout(this.scanTimer);
    this.scanTimer = -1;
    try { if (this.scanning) ble.stopBLEScan(); } catch (_) {}
    try { if (this.scanCallback) ble.off('BLEDeviceFind', this.scanCallback); } catch (_) {}
    this.scanCallback = undefined;
    this.scanning = false;
  }
  refreshPaired(): void {
    const previous: Map<string, PairedPod> = new Map<string, PairedPod>();
    this.paired.forEach((item: PairedPod) => { previous.set(item.id, item); });
    this.paired = [];
    let connected: string[] = [];
    try { connected = a2dp.createA2dpSrcProfile().getConnectedDevices(); this.trace('CLASSIC audioDevices=' + connected.length); } catch (_) {}
    connection.getPairedDevices().forEach((id: string) => {
      const item = new PairedPod(); item.id = id; item.connected = connected.includes(id);
      try { item.name = connection.getRemoteDeviceName(id) || id; } catch (_) { item.name = id; }
      const model = (this.prefs?.getSync('model_' + id, 0) as number) || 0;
      item.single = [0x0a20, 0x1f20, 0x2d20].includes(model);
      // Include all paired devices: renamed AirPods may not contain “AirPods”.
      this.paired.push(item);
      const last = previous.get(id);
      if (last) {
        item.left = last.left; item.right = last.right; item.caseBattery = last.caseBattery;
        item.leftCharging = last.leftCharging; item.rightCharging = last.rightCharging;
        item.caseCharging = last.caseCharging; item.batteryAt = last.batteryAt;
      }
    });
    this.subscribeSystemBattery();
    this.refreshSystemBattery().catch(() => {});
  }
  select(pod: PodState): void {
    this.disconnect(); this.selected = pod;
    this.message = '已选择附近广播；要控制耳机，请选择已配对的设备连接'; this.changed();
  }
  async connect(context: common.UIAbilityContext, pod: PairedPod): Promise<void> {
    if (this.pendingSocketToken >= 0) {
      this.trace('CONNECT suppressed: system callback still pending');
      this.message = '上次系统连接尚未返回，请关闭再打开系统蓝牙后重试；可继续查看广播电量'; this.changed(); return;
    }
    this.disconnect();
    const token = ++this.generation;
    try {
      if (!await this.authorize(context, () => token === this.generation) || token !== this.generation) return;
      if (this.prefs) { await this.prefs.put('last_control_device', pod.id); await this.prefs.flush(); }
      if (token !== this.generation || !PrivacyConsent.isAccepted()) return;
      const selectedBeforeConnect = this.selected;
      this.fallbackBroadcast = this.devices.find((item: PodState) => item.id === this.selected.id);
      if (!this.paired.some((item: PairedPod) => item.id === pod.id)) this.paired.push(pod);
      this.selected = new PodState(); this.selected.id = pod.id; this.selected.name = pod.name; this.selected.source = 'paired';
      this.selected.model = (this.prefs?.getSync('model_' + pod.id, 0) as number) || 0;
      // The selected BLE advertisement can hint the model for this paired
      // device (display-only, it does not change address ownership). Only use
      // it when the paired id has no explicitly saved model.
      if (this.selected.model === 0 && selectedBeforeConnect.source === 'broadcast' && selectedBeforeConnect.model > 0) {
        this.selected.model = selectedBeforeConnect.model;
        if (this.prefs) { await this.prefs.put('model_' + pod.id, this.selected.model); await this.prefs.flush(); }
        if (token !== this.generation) return;
      }
      this.selected.single = [0x0a20, 0x1f20, 0x2d20].includes(this.selected.model);
      this.selected.left = pod.left ?? -1; this.selected.right = pod.right ?? -1;
      this.selected.caseBattery = pod.caseBattery ?? -1;
      this.selected.leftCharging = pod.leftCharging ?? false; this.selected.rightCharging = pod.rightCharging ?? false;
      this.selected.caseCharging = pod.caseCharging ?? false; this.selected.batteryAt = pod.batteryAt ?? 0;
      if (pod.connected === false) {
        // AACP rides on the classic ACL. Ask the system (the only component
        // allowed to dial profiles) to bring up the paired audio profiles and
        // wait for its a2dp callback; connecting the control channel before
        // audio is up fails with 2900099.
        this.phase = 'audio'; this.connecting = true;
        this.message = '正在连接系统蓝牙音频，连接后将自动尝试控制通道…'; this.changed();
        this.trace('AUDIO connect allowed profiles');
        const onAudioError = (error: BusinessError): void => {
          if (token !== this.generation) return;
          this.trace('AUDIO connect rejected code=' + error.code);
          this.connecting = false;
          this.message = '无法连接系统蓝牙音频，请确认耳机已佩戴且在范围内'; this.changed();
        };
        try {
          connection.connectAllowedProfiles(pod.id).catch(onAudioError);
        } catch (error) { onAudioError(error as BusinessError); }
        this.connectTimer = setTimeout(() => {
          if (token !== this.generation) return;
          this.connecting = false; this.phase = 'timeout';
          this.message = '未能连接系统蓝牙音频，请确认耳机已佩戴且在充电盒外'; this.changed();
        }, 10000);
        return;
      }
      this.onConnected(this.selected);
      this.phase = 'socket'; this.trace('CONNECT request secure=true psm=4097');
      this.connecting = true; this.message = '正在连接耳机控制通道…'; this.changed();
      this.connectTimer = setTimeout(() => {
        if (token !== this.generation) return;
        const stage = this.phase;
        this.trace('TIMEOUT stage=' + stage);
        this.disconnect();
        const fallback = this.fallbackBroadcast;
        if (fallback) this.selected = this.devices.find((item: PodState) => item.id === fallback.id) || fallback;
        this.phase = 'timeout';
        this.message = stage === 'socket'
          ? '系统控制通道未建立（蓝牙栈拒绝 L2CAP）；控制暂不可用，电量仍可读取'
          : '控制通道已建立，但耳机未回报状态；请重试连接'; this.changed();
      }, 12000);
      this.pendingSocketToken = token;
      socket.sppConnect(pod.id, { uuid: '74ec2172-0bad-4d01-8f77-997b2be0722a', secure: true,
        type: socket.SppType.SPP_L2CAP, psm: 0x1001 }, (error: BusinessError, id: number) => {
        if (this.pendingSocketToken === token) this.pendingSocketToken = -1;
        if (token !== this.generation) {
          if (!error && id >= 0) socket.sppCloseClientSocket(id);
          return;
        }
        this.trace('CONNECT callback code=' + (error ? error.code : 0));
        if (error) { this.disconnect(); this.fail('连接失败，请检查配对与耳机状态', error); return; }
        this.socketId = id; this.phase = 'handshake'; this.trace('SOCKET connected');
        if (this.connectTimer >= 0) clearTimeout(this.connectTimer);
        this.connectTimer = setTimeout(() => {
          if (token !== this.generation) return;
          this.trace('TIMEOUT stage=handshake'); this.disconnect(); this.phase = 'timeout';
          const fallback = this.fallbackBroadcast;
          if (fallback) this.selected = this.devices.find((item: PodState) => item.id === fallback.id) || fallback;
          this.message = '控制通道已建立，但未收到有效 AACP 回报；广播电量可独立查看'; this.changed();
        }, 12000);
        try {
          this.readCallback = (data: ArrayBuffer): void => {
            if (token !== this.generation || this.socketId !== id || !PrivacyConsent.isAccepted()) return;
            this.trace('RX bytes=' + data.byteLength);
            this.stream.feed(new Uint8Array(data)).forEach((event: AacpEvent) => { this.receive(event); });
          };
          socket.on('sppRead', id, this.readCallback);
          this.write(Aacp.handshake(), 'handshake');
          this.write(Aacp.features(), 'features');
          this.write(Aacp.subscribe(), 'subscribe');
          this.message = '通道已建立，等待耳机状态回报…';
          this.healthTimer = setInterval(() => {
            if (token !== this.generation || this.socketId !== id) return;
            try {
              if (!socket.isConnected(id)) { this.disconnect(); this.message = '耳机连接已断开'; this.changed(); }
            } catch (_) { this.disconnect(); this.message = '耳机连接已断开'; this.changed(); }
          }, 2000);
        } catch (err) { this.disconnect(); this.fail('握手失败', err as BusinessError); }
        this.changed();
      });
    } catch (error) {
      if (this.pendingSocketToken === token) this.pendingSocketToken = -1;
      if (token !== this.generation) return;
      this.disconnect(); this.fail('无法连接', error as BusinessError);
    }
  }
  private receive(event: AacpEvent): void {
    this.trace('EVENT opcode=' + event.opcode.toString(16) + ' command=' + event.command + ' value=' + event.value);
    const newlyReady = !this.ready;
    this.phase = 'ready'; this.selected.source = 'control';
    if (this.connectTimer >= 0) clearTimeout(this.connectTimer);
    this.connectTimer = -1; this.ready = true; this.connecting = false;
    this.selected.seenAt = Date.now();
    if (this.pending < 0) this.message = '耳机控制已连接';
    if (event.opcode === 9) {
      this.settings.set(event.command, event.value);
      if (event.command === this.pending && event.value === this.expected) {
        clearTimeout(this.commandTimer); this.pending = -1; this.message = '设置已由耳机确认';
      }
    } else if (event.opcode === 0x1d) {
      const model = modelFromNumber(event.modelNumber);
      if (model) { this.selected.model = model; this.selected.single = [0x0a20, 0x1f20, 0x2d20].includes(model); }
    } else if (event.opcode === 6) {
      this.selected.wearKnown = true;
      this.selected.leftInEar = event.value === 0;
      this.selected.rightInEar = event.second === 0;
    } else if (event.opcode === 4) this.updateBattery(event);
    this.changed();
    if (newlyReady) this.onConnected(this.selected);
  }
  private updateBattery(event: AacpEvent): void {
    if ((this.selected.single && event.batteries.length === 1) || event.batteries.some((battery) => [2, 4, 8].includes(battery.component))) this.selected.batteryAt = Date.now();
    if (this.selected.single && event.batteries.length === 1) {
      this.selected.left = event.batteries[0].level; this.selected.leftCharging = event.batteries[0].charging; return;
    }
    event.batteries.forEach((battery) => {
      if (battery.component === 4) { this.selected.left = battery.level; this.selected.leftCharging = battery.charging; }
      if (battery.component === 2) { this.selected.right = battery.level; this.selected.rightCharging = battery.charging; }
      if (battery.component === 8) { this.selected.caseBattery = battery.level; this.selected.caseCharging = battery.charging; }
    });
  }
  send(command: number, value: number): void {
    if (!this.ready || this.pending >= 0) return;
    if ((command === 0x0d || command === 0x1b) && !hasAnc(this.selected.model)) return;
    if ((command === 0x28 || command === 0x26 || (command === 0x0d && value === 4)) && !hasAdaptive(this.selected.model)) return;
    try {
      this.write(Aacp.control(command, value), 'control command=' + command + ' value=' + value);
      this.pending = command; this.expected = value; this.message = '已发送，等待耳机确认…';
      this.commandTimer = setTimeout(() => {
        this.pending = -1; this.message = '耳机未确认设置，请重试（部分型号不支持此功能）'; this.changed();
      }, 4000);
    } catch (error) { this.disconnect(); this.fail('发送失败', error as BusinessError); }
    this.changed();
  }
  async setModel(model: number): Promise<void> {
    const targetId = this.selected.id || (this.prefs?.getSync('last_control_device', '') as string) || '';
    this.selected.model = model;
    this.selected.single = [0x0a20, 0x1f20, 0x2d20].includes(model);
    const current = this.paired.find((pod: PairedPod) => pod.id === targetId);
    if (current) current.single = this.selected.single;
    this.changed();
    if (this.prefs && targetId) {
      await this.prefs.put('model_' + targetId, model); await this.prefs.flush();
    }
  }
  async saveAlias(name: string): Promise<void> {
    if (!this.prefs || !this.selected.id) return;
    await this.prefs.put('alias_' + this.selected.id, name.trim()); await this.prefs.flush();
    this.changed();
  }
  alias(): string {
    if (!this.prefs || !this.selected.id) return this.selected.name;
    return (this.prefs.getSync('alias_' + this.selected.id, this.selected.name) as string) || this.selected.name;
  }
  private isCharging(state: connection.DeviceChargeState): boolean {
    return state === connection.DeviceChargeState.DEVICE_NORMAL_CHARGE_IN_CHARGING ||
      state === connection.DeviceChargeState.DEVICE_SUPER_CHARGE_IN_CHARGING;
  }
  private audioConnected(id: string): boolean {
    try { return a2dp.createA2dpSrcProfile().getConnectedDevices().includes(id); } catch (_) { return false; }
  }
  private subscribeSystemBattery(): void {
    if (this.batterySubscribed) return;
    try {
      connection.on('batteryChange', this.batteryCallback);
      this.batterySubscribed = true;
      this.trace('SYSTEM battery listener registered');
    } catch (error) {
      this.trace('SYSTEM battery listener unavailable code=' + (error as BusinessError).code);
    }
  }
  async refreshSystemBattery(): Promise<void> {
    if (!PrivacyConsent.isAccepted() || !this.batterySubscribed) return;
    const targets: string[] = [];
    this.paired.forEach((item: PairedPod) => {
      // A disconnected device can return an all-zero BatteryInfo on some
      // HarmonyOS builds. Only connected (A2DP) devices have real battery.
      if (item.connected) targets.push(item.id);
    });
    for (const id of targets) {
      if (!PrivacyConsent.isAccepted()) return;
      try {
        const info = await connection.getRemoteDeviceBatteryInfo(id);
        if (PrivacyConsent.isAccepted()) this.applySystemBattery(id, info);
      } catch (error) {
        // Older systems or non-earbud devices have no battery report. This is
        // only a fallback; the AACP path and BLE broadcast remain independent.
        this.trace('SYSTEM battery unavailable code=' + (error as BusinessError).code);
      }
    }
  }
  private applySystemBattery(id: string, info: connection.BatteryInfo): void {
    const item = this.paired.find((pod: PairedPod) => pod.id === id);
    if (!item || !this.audioConnected(id)) return;
    const left = info.leftEarBatteryLevel;
    const right = info.rightEarBatteryLevel;
    const box = info.boxBatteryLevel;
    const general = info.batteryLevel;
    if (left < 0 && right < 0 && box < 0 && general < 0) {
      this.trace('SYSTEM battery empty');
      return;
    }
    if (left >= 0 || right >= 0 || box >= 0) {
      item.left = left >= 0 ? left : -1; item.right = right >= 0 ? right : -1;
      item.caseBattery = box >= 0 ? box : -1;
      item.leftCharging = left >= 0 && this.isCharging(info.leftEarChargeState);
      item.rightCharging = right >= 0 && this.isCharging(info.rightEarChargeState);
      item.caseCharging = box >= 0 && this.isCharging(info.boxChargeState);
    } else {
      // Single-part headsets report only the general battery level.
      item.left = general; item.right = -1; item.caseBattery = -1;
      item.leftCharging = false; item.rightCharging = false; item.caseCharging = false;
    }
    item.batteryAt = Date.now();
    this.trace('SYSTEM battery left=' + item.left + ' right=' + item.right + ' case=' + item.caseBattery);
    if (this.selected.id === id) {
      this.selected.left = item.left; this.selected.right = item.right;
      this.selected.caseBattery = item.caseBattery;
      this.selected.leftCharging = item.leftCharging; this.selected.rightCharging = item.rightCharging;
      this.selected.caseCharging = item.caseCharging;
      this.selected.batteryAt = item.batteryAt; this.selected.seenAt = item.batteryAt;
    }
    this.changed();
  }
  disconnect(): void {
    this.generation++;
    if (this.connectTimer >= 0) clearTimeout(this.connectTimer);
    if (this.commandTimer >= 0) clearTimeout(this.commandTimer);
    if (this.healthTimer >= 0) clearInterval(this.healthTimer);
    this.connectTimer = -1; this.commandTimer = -1; this.healthTimer = -1;
    if (this.socketId >= 0) {
      try { if (this.readCallback) socket.off('sppRead', this.socketId, this.readCallback); } catch (_) {}
      try { socket.sppCloseClientSocket(this.socketId); } catch (_) {}
    }
    this.phase = 'idle';
    // The SDK may never invoke the sppConnect callback (seen on HarmonyOS 7
    // when the L2CAP PSM is rejected). Do not let that stale native request
    // block every future connection attempt until Bluetooth is toggled.
    this.pendingSocketToken = -1;
    if (this.selected.source === 'control') this.selected.source = 'paired';
    this.socketId = -1; this.ready = false; this.connecting = false; this.pending = -1;
    this.readCallback = undefined;
    this.stream.reset(); this.settings.clear();
    this.onDisplayChange();
  }
  dispose(): void {
    this.lifecycleGeneration++; this.autoAttempted = false;
    if (this.batterySubscribed) {
      try { connection.off('batteryChange', this.batteryCallback); } catch (_) {}
      this.batterySubscribed = false;
    }
    try { this.audioProfile?.off('connectionStateChange', this.audioCallback); } catch (_) {}
    this.audioProfile = undefined; this.uiContext = undefined;
    this.endPersistentScan(); this.disconnect();
    if (this.initialized) { access.off('stateChange', this.stateCallback); this.initialized = false; }
  }
  private fail(prefix: string, error: BusinessError): void {
    this.trace('ERROR ' + prefix + ' code=' + error.code);
    this.message = `${prefix}（${error.code ?? '未知错误'}）：${error.message ?? ''}`; this.changed();
  }
}

// A fresh snapshot makes external Bluetooth callbacks observable by ArkUI.
export class PodsView {
  devices: PodState[] = [];
  paired: PairedPod[] = [];
  selected: PodState = new PodState();
  scanning: boolean = false;
  connecting: boolean = false;
  ready: boolean = false;
  message: string = '';
  pending: number = -1;
  settings: Map<number, number> = new Map<number, number>();
  alias: string = '';
  system?: PairedPod = undefined;
  constructor(source?: PodsService) {
    if (!source) return;
    this.devices = source.devices.slice(); this.paired = source.paired.slice();
    this.selected = source.selected; this.scanning = source.scanning;
    this.connecting = source.connecting; this.ready = source.ready; this.message = source.message;
    this.pending = source.pending; this.settings = new Map<number, number>(source.settings); this.alias = source.alias();
    const system = source.paired.find((pod: PairedPod) => pod.connected && pod.batteryAt > 0);
    this.system = system;
  }
}
