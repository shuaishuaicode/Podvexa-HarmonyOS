// SPDX-License-Identifier: GPL-3.0-or-later
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('../CloudProgram/node_modules/typescript');
const root = path.resolve(__dirname, '../Application/entry/src/main/ets');
const timers = new Map(); let timerId = 0;
const mockTimeout = (fn, delay) => { timers.set(++timerId, { fn, delay }); return timerId; };
const mockClear = (id) => timers.delete(id);
let connectCallback, readCallback, stateCallback, scanCallback;
let batteryInfo, batteryListener;
let profileConnects = [];
let permissionRequest = async () => ({ authResults: [permission] });
const writes = [], closed = [];
const bluetooth = {
  access: { BluetoothState: { STATE_ON: 2 }, getState: () => 2, on: (_, cb) => { stateCallback = cb; }, off() {} },
  ble: { ScanDuty: { SCAN_MODE_LOW_LATENCY: 2 }, on(_, cb) { scanCallback = cb; }, off() {}, startBLEScan() {}, stopBLEScan() {} },
  connection: {
    getPairedDevices: () => ['paired'], getRemoteDeviceName: () => 'My Pods',
    DeviceChargeState: {
      DEVICE_NORMAL_CHARGE_NOT_CHARGED: 0, DEVICE_NORMAL_CHARGE_IN_CHARGING: 1,
      DEVICE_SUPER_CHARGE_NOT_CHARGED: 2, DEVICE_SUPER_CHARGE_IN_CHARGING: 3
    },
    on: (type, callback) => { if (type === 'batteryChange') batteryListener = callback; },
    off: (type, callback) => { if (type === 'batteryChange' && (!callback || callback === batteryListener)) batteryListener = undefined; },
    connectAllowedProfiles: async id => { profileConnects.push(id); },
    getRemoteDeviceBatteryInfo: async id => {
      if (!batteryInfo) throw { code: 2900099 };
      return batteryInfo;
    }
  },
  socket: {
    SppType: { SPP_L2CAP: 1 }, sppConnect: (id, options, cb) => { assert.equal(options.psm, 0x1001); connectCallback = cb; },
    on: (_, id, cb) => { readCallback = cb; }, off() {}, sppCloseClientSocket: id => closed.push(id),
    sppWrite: (id, bytes) => writes.push(new Uint8Array(bytes)), isConnected: () => true
  }
};
let permission = 0;
const stored = new Map();
const prefs = { getSync: (k, fallback) => stored.has(k) ? stored.get(k) : fallback,
  delete: async k => stored.delete(k), put: async (k, v) => stored.set(k, v), flush: async () => {} };
const mocks = {
  '@kit.ConnectivityKit': bluetooth,
  '@kit.AbilityKit': { abilityAccessCtrl: { createAtManager: () => ({ requestPermissionsFromUser: () => permissionRequest() }) } },
  '@kit.ArkData': { preferences: { getPreferences: async () => prefs } }
};
const cache = new Map();
function load(file) {
  file = path.resolve(file);
  if (cache.has(file)) return cache.get(file).exports;
  const module = { exports: {} }; cache.set(file, module);
  const output = ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { target: ts.ScriptTarget.ES2021, module: ts.ModuleKind.CommonJS } }).outputText;
  const localRequire = spec => spec.startsWith('.') ? load(path.resolve(path.dirname(file), spec + '.ets')) : (mocks[spec] || {});
  new Function('require', 'module', 'exports', 'setTimeout', 'clearTimeout', 'setInterval', 'clearInterval', output)(
    localRequire, module, module.exports, mockTimeout, mockClear, mockTimeout, mockClear);
  return module.exports;
}
const { PodState } = load(root + '/model/Pods.ets');
const { Continuity } = load(root + '/protocol/Continuity.ets');
const { Aacp, AacpStream } = load(root + '/protocol/Aacp.ets');
const { PodsService, PodsView } = load(root + '/services/PodsService.ets');
const hex = s => new Uint8Array(Buffer.from(s.replaceAll(' ', ''), 'hex'));
let count = 0;
async function test(name, fn) {
  await fn(); count++; console.log('PASS ' + name);
}
(async () => {
  const { PrivacyConsent } = load(root + '/account/PrivacyConsent.ets');
  await PrivacyConsent.initialize({}); await PrivacyConsent.accept();
  for (const fixture of require('./capod-fixtures.json')) {
    await test(`CAPod ${fixture.source} #${fixture.index}`, () => {
      const pod = Continuity.decodeManufacturer(hex(fixture.hex), 'test', -60);
      assert.ok(pod);
      for (const [key, value] of Object.entries(fixture.expected)) assert.equal(pod[key], value, key);
    });
  }
  const fixture = hex(require('./capod-fixtures.json')[0].hex);
  await test('BLE AD structure skips flags and parses Apple manufacturer only', () => {
    const ad = new Uint8Array([2, 1, 6, fixture.length + 3, 255, 76, 0, ...fixture]);
    assert.equal(Continuity.decodeAdvertisement(ad, 'identity', -45).id, 'identity');
    ad[5] = 77; assert.equal(Continuity.decodeAdvertisement(ad, 'test', -60), undefined);
  });
  await test('Truncated data, bad prefix, non-status frame are rejected', () => {
    for (let i = 0; i < fixture.length; i++) assert.equal(Continuity.decodeManufacturer(fixture.slice(0, i), '', 0), undefined);
    const invalid = fixture.slice(); invalid[2] = 7;
    assert.equal(Continuity.decodeManufacturer(invalid, '', 0), undefined);
    assert.equal(Continuity.decodeAdvertisement(hex('1eff4c000719'), '', 0), undefined);
  });
  await test('Out-of-case broadcast cannot claim an open lid', () => {
    const p = fixture.slice(); p[5] = 0x10; p[8] = 0;
    assert.equal(Continuity.decodeManufacturer(p, '', 0).lid, '未知');
    p[5] = 0x44; assert.equal(Continuity.decodeManufacturer(p, '', 0).lid, '已打开');
    p[8] = 8; assert.equal(Continuity.decodeManufacturer(p, '', 0).lid, '已关闭');
  });
  await test('Max 2 uses actual earcup sensors rather than always-set bit 5', () => {
    const p = fixture.slice(); p[3] = 0x2d; p[4] = 0x20; p[5] = 0x20;
    assert.equal(Continuity.decodeManufacturer(p, '', 0).leftInEar, false);
    p[5] = 0x22; assert.equal(Continuity.decodeManufacturer(p, '', 0).leftInEar, true);
    p[5] = 0x28; assert.equal(Continuity.decodeManufacturer(p, '', 0).leftInEar, true);
  });
  await test('AACP published wire format for listening mode', () => {
    assert.deepEqual(Aacp.control(13, 2), hex('0400040009000d02000000'));
    assert.equal(Aacp.handshake().length, 16);
    assert.deepEqual(Aacp.subscribe(), hex('040004000f00ffffffff'));
  });
  await test('AACP battery component ordering and unavailable values', () => {
    const event = Aacp.decode(hex('04000400040003020150020004016401000801ff0400'));
    assert.equal(event.batteries.length, 3);
    assert.deepEqual(event.batteries.map(b => [b.component, b.level, b.charging]), [[2,80,false],[4,100,true],[8,-1,false]]);
    assert.equal(Aacp.decode(hex('040004000400030201')), undefined);
  });
  await test('Settings and wear reports cannot refresh a cached battery timestamp', () => {
    const service=new PodsService();const realNow=Date.now;let time=100000;Date.now=()=>time;
    try {
      service.receive(Aacp.decode(hex('0400040004000104012a0200')));assert.equal(service.selected.batteryAt,100000);
      time=200000;service.receive(Aacp.decode(Aacp.control(13,2)));assert.equal(service.selected.seenAt,200000);assert.equal(service.selected.batteryAt,100000);
      service.receive({opcode:4,batteries:[{component:99,level:80,charging:false}]});assert.equal(service.selected.batteryAt,100000);
    } finally {Date.now=realNow;service.dispose();}
  });
  await test('AACP supports a single component headset report', () => {
    assert.equal(Aacp.decode(hex('0400040004000104012a0200')).batteries[0].level, 42);
  });
  await test('AACP split and coalesced reads preserve all control events', () => {
    const stream = new AacpStream(); const p = Aacp.control(13, 3);
    assert.equal(stream.feed(p.slice(0, 5)).length, 0);
    const events = stream.feed(new Uint8Array([...p.slice(5), ...Aacp.control(10, 1)]));
    assert.deepEqual(events.map(e => [e.command, e.value]), [[13,3],[10,1]]);
    stream.feed(new Uint8Array(9000)); assert.equal(stream.feed(p).length, 1);
  });
  await test('Connection becomes ready only after an earphone report', async () => {
    const service = new PodsService(); await service.initialize({});
    await service.connect({}, { id: 'paired', name: 'My Pods' });
    connectCallback(null, 7); assert.equal(service.ready, false);
    assert.equal(writes.length, 3); assert.ok(readCallback);
    readCallback(Aacp.control(13, 3).buffer);
    assert.equal(service.ready, true); assert.equal(service.settings.get(13), 3);
    await service.setModel(0x2420);
    service.send(13, 2);
    assert.equal(service.settings.get(13), 3); assert.equal(service.pending, 13);
    readCallback(Aacp.control(13, 4).buffer); assert.equal(service.pending, 13);
    readCallback(Aacp.control(13, 2).buffer); assert.equal(service.pending, -1);
    assert.equal(service.settings.get(13), 2);
    const view = new PodsView(service); assert.equal(view.ready, true);
    service.disconnect(); assert.equal(service.ready, false); assert.ok(closed.includes(7));
    service.dispose();
  });
  await test('Late socket callback is closed after cancellation', async () => {
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'Pods' });
    const late = connectCallback; service.disconnect(); late(null, 99);
    assert.ok(closed.includes(99)); assert.equal(service.ready, false);
  });
  await test('Permission denial never opens a socket', async () => {
    const service = new PodsService(); permission = -1; const previous = connectCallback;
    await service.connect({}, { id: 'paired', name: 'Pods' });
    assert.equal(connectCallback, previous); assert.match(service.message, /权限/); permission = 0;
  });
  await test('Missing confirmation times out without optimistic setting changes', async () => {
    const service = new PodsService(); await service.initialize({});
    await service.connect({}, { id: 'paired', name: 'Pods' }); connectCallback(null, 8);
    readCallback(Aacp.control(13, 3).buffer); await service.setModel(0x2420); service.send(13, 2);
    [...timers.values()].find(t => t.delay === 4000).fn();
    assert.equal(service.pending, -1); assert.equal(service.settings.get(13), 3); assert.match(service.message, /未确认/);
    service.dispose();
  });
  await test('Bluetooth off releases connection and scanning', async () => {
    const service = new PodsService(); await service.initialize({}); await service.startScan({});
    stateCallback(0); assert.equal(service.scanning, false); assert.equal(service.ready, false);
    service.dispose();
  });
  await test('Disconnect while Bluetooth authorization is pending cannot reopen a connection', async () => {
    const service = new PodsService(); const previous = connectCallback;
    let resolve; permissionRequest = () => new Promise(done => { resolve = done; });
    const pending = service.connect({}, { id: 'paired', name: 'Pods' });
    service.disconnect(); resolve({ authResults: [0] }); await pending;
    permissionRequest = async () => ({ authResults: [permission] });
    assert.equal(connectCallback, previous); assert.equal(service.connecting, false); service.dispose();
  });
  await test('Stopping a scan while authorization is pending cannot start it afterwards', async () => {
    const service = new PodsService();
    let resolve; permissionRequest = () => new Promise(done => { resolve = done; });
    const pending = service.startScan({}); service.stopScan(); resolve({ authResults: [0] }); await pending;
    permissionRequest = async () => ({ authResults: [permission] });
    assert.equal(service.scanning, false); service.dispose();
  });
  await test('Old socket reports cannot mark a disconnected or different device as ready', async () => {
    const service = new PodsService(); await service.connect({}, { id: 'old', name: 'Old Pods' });
    connectCallback(null, 77); const oldRead = readCallback; service.disconnect();
    oldRead(Aacp.control(13, 3).buffer); assert.equal(service.ready, false);
    await service.connect({}, { id: 'new', name: 'New Pods' }); connectCallback(null, 78);
    oldRead(Aacp.control(13, 3).buffer); assert.equal(service.ready, false); assert.equal(service.settings.size, 0);
    readCallback(Aacp.control(13, 2).buffer); assert.equal(service.ready, true); service.dispose();
  });
  await test('Stopped scan callbacks cannot publish fresh-looking old advertisements', async () => {
    const service = new PodsService(); await service.startScan({}); const oldScan = scanCallback;
    service.stopScan(); await service.startScan({});
    const ad = new Uint8Array([fixture.length + 3, 255, 76, 0, ...fixture]);
    oldScan([{ data: ad.buffer, deviceId: 'stale-device', rssi: -40 }]); assert.equal(service.devices.length, 0);
    scanCallback([{ data: ad.buffer, deviceId: 'current-device', rssi: -40 }]); assert.equal(service.devices.length, 1);
    service.dispose();
  });
  await test('A stale paired device name cannot prevent nearby discovery', async () => {
    const getPaired = bluetooth.connection.getPairedDevices, getName = bluetooth.connection.getRemoteDeviceName;
    bluetooth.connection.getPairedDevices = () => ['paired', 'stale'];
    bluetooth.connection.getRemoteDeviceName = id => { if (id === 'stale') throw Error('device unavailable'); return 'My Pods'; };
    const service = new PodsService(); await service.startScan({});
    bluetooth.connection.getPairedDevices = getPaired; bluetooth.connection.getRemoteDeviceName = getName;
    assert.equal(service.scanning, true); assert.equal(service.paired[1].name, 'stale'); service.dispose();
  });
  await test('An old permission rejection cannot replace a newer connection status', async () => {
    const service = new PodsService(); let resolve;
    permissionRequest = () => new Promise(done => { resolve = done; });
    const pending = service.connect({}, { id: 'old', name: 'Old Pods' });
    permissionRequest = async () => ({ authResults: [permission] });
    await service.connect({}, { id: 'new', name: 'New Pods' }); connectCallback(null, 89);
    readCallback(Aacp.control(13, 3).buffer); const message = service.message;
    resolve({ authResults: [-1] }); await pending;
    assert.equal(service.ready, true); assert.equal(service.message, message); service.dispose();
  });
  await test('Initialization finishing after disposal cannot register Bluetooth callbacks', async () => {
    const getPrefs = mocks['@kit.ArkData'].preferences.getPreferences;
    let resolve; mocks['@kit.ArkData'].preferences.getPreferences = () => new Promise(done => { resolve = done; });
    const service = new PodsService(); const previous = stateCallback;
    const pending = service.initialize({}); service.dispose(); resolve(prefs); await pending;
    mocks['@kit.ArkData'].preferences.getPreferences = getPrefs;
    assert.equal(stateCallback, previous);
  });
  await test('A failed classic control attempt restores the explicitly selected BLE battery without address guessing', async () => {
    const service = new PodsService(); await service.startScan({});
    const ad = new Uint8Array([fixture.length + 3,255,76,0,...fixture]);
    scanCallback([{data:ad.buffer,deviceId:'ble-identity',rssi:-40}]);
    service.select(service.devices[0]); const battery = service.selected.left;
    await service.connect({}, {id:'paired',name:'Pods'});
    assert.equal(service.scanning,true); assert.equal(service.selected.source,'paired');
    const timer=[...timers.values()].filter(t=>t.delay===12000).at(-1); timer.fn();
    assert.equal(service.selected.id,'ble-identity'); assert.equal(service.selected.left,battery);
    assert.equal(service.ready,false); assert.equal(service.phase,'timeout');
    service.dispose();
  });
  await test('Scan expiry cannot replace a socket timeout diagnosis', async () => {
    const service=new PodsService(); await service.startScan({});
    const scanEnd=[...timers.values()].filter(t=>t.delay===30000).at(-1);
    await service.connect({}, {id:'paired',name:'Pods'});
    [...timers.values()].filter(t=>t.delay===12000).at(-1).fn(); const message=service.message;
    scanEnd.fn(); assert.equal(service.message,message); service.dispose();
  });
  await test('A socket callback alone is not a ready AACP session and starts its own report timeout', async () => {
    const service=new PodsService(); await service.connect({}, {id:'paired',name:'Pods'});
    connectCallback(null,123); assert.equal(service.phase,'handshake'); assert.equal(service.ready,false);
    readCallback(Aacp.control(13,2).buffer);assert.equal(service.phase,'ready');assert.equal(service.selected.source,'control');service.dispose();
  });
  await test('Automatic discovery only connects the current system audio target', async () => {
    bluetooth.a2dp={createA2dpSrcProfile:()=>({getConnectedDevices:()=>['paired']})};
    const oldName=bluetooth.connection.getRemoteDeviceName;bluetooth.connection.getRemoteDeviceName=()=> 'AirPods';
    const service=new PodsService();await service.initialize({});await service.resumeDiscovery({});
    assert.equal(service.connecting,true);assert.equal(service.paired[0].connected,true);service.dispose();
    bluetooth.connection.getRemoteDeviceName=oldName;delete bluetooth.a2dp;
  });
  await test('Disconnected paired devices are not automatically dialed', async () => {
    bluetooth.a2dp={createA2dpSrcProfile:()=>({getConnectedDevices:()=>[]})};
    const service=new PodsService();await service.initialize({});await service.resumeDiscovery({});
    assert.equal(service.connecting,false);assert.equal(service.scanning,true);service.dispose();delete bluetooth.a2dp;
  });
  await test('A timed-out native socket request no longer blocks every later connection attempt', async () => {
    const service=new PodsService();await service.connect({}, {id:'paired',name:'Pods'});const original=connectCallback;
    await service.connect({}, {id:'paired',name:'Pods'});assert.equal(connectCallback,original);
    assert.match(service.message,/尚未返回/);
    [...timers.values()].filter(t=>t.delay===12000).at(-1).fn();
    await service.connect({}, {id:'paired',name:'Pods'});
    assert.notEqual(connectCallback,original);assert.equal(service.phase,'socket');
    assert.equal(service.ready,false);service.dispose();
  });
  const tick = async () => { for (let i = 0; i < 60; i++) await Promise.resolve(); };
  await test('System Bluetooth battery fills the paired device while AACP is not ready', async () => {
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => ['paired'] }) };
    batteryInfo = { batteryLevel: -1, leftEarBatteryLevel: 82, leftEarChargeState: 1,
      rightEarBatteryLevel: 64, rightEarChargeState: 0, boxBatteryLevel: 50, boxChargeState: 3 };
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: true });
    assert.ok(batteryListener, 'batteryChange listener must be registered after permission');
    await service.refreshSystemBattery();
    assert.equal(service.ready, false);
    assert.equal(service.selected.left, 82); assert.equal(service.selected.right, 64);
    assert.equal(service.selected.caseBattery, 50);
    assert.equal(service.selected.leftCharging, true); assert.equal(service.selected.rightCharging, false);
    assert.equal(service.selected.caseCharging, true);
    assert.ok(service.selected.batteryAt > 0);
    batteryInfo = { ...batteryInfo, leftEarBatteryLevel: 80, rightEarBatteryLevel: 61 };
    batteryListener(batteryInfo); await tick();
    assert.equal(service.selected.left, 80); assert.equal(service.selected.right, 61);
    const view = new PodsView(service);
    assert.equal(view.selected.left, 80);
    service.dispose();
    assert.equal(batteryListener, undefined, 'listener must be removed on dispose');
    batteryInfo = undefined; delete bluetooth.a2dp;
  });
  await test('System battery survives a paired refresh and stays separate from AACP state', async () => {
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => ['paired'] }) };
    batteryInfo = { batteryLevel: -1, leftEarBatteryLevel: 71, leftEarChargeState: 0,
      rightEarBatteryLevel: 72, rightEarChargeState: 0, boxBatteryLevel: -1, boxChargeState: 0 };
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: true });
    await service.refreshSystemBattery();
    service.refreshPaired();
    assert.equal(service.paired[0].left, 71);
    assert.equal(service.paired[0].batteryAt, service.selected.batteryAt);
    assert.equal(service.ready, false); assert.equal(service.settings.size, 0);
    assert.equal(service.selected.caseBattery, -1);
    service.dispose(); batteryInfo = undefined; delete bluetooth.a2dp;
  });
  await test('Single-part headset uses the general battery level', async () => {
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => ['paired'] }) };
    batteryInfo = { batteryLevel: 58, leftEarBatteryLevel: -1, leftEarChargeState: 0,
      rightEarBatteryLevel: -1, rightEarChargeState: 0, boxBatteryLevel: -1, boxChargeState: 0 };
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: true });
    await service.refreshSystemBattery();
    assert.equal(service.selected.left, 58); assert.equal(service.selected.right, -1);
    assert.equal(service.selected.caseBattery, -1);
    service.dispose(); batteryInfo = undefined; delete bluetooth.a2dp;
  });
  await test('An empty system battery report never clears previously shown system battery', async () => {
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => ['paired'] }) };
    batteryInfo = { batteryLevel: -1, leftEarBatteryLevel: 66, leftEarChargeState: 0,
      rightEarBatteryLevel: 67, rightEarChargeState: 0, boxBatteryLevel: 68, boxChargeState: 0 };
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: true });
    await service.refreshSystemBattery();
    batteryInfo = { batteryLevel: -1, leftEarBatteryLevel: -1, leftEarChargeState: 0,
      rightEarBatteryLevel: -1, rightEarChargeState: 0, boxBatteryLevel: -1, boxChargeState: 0 };
    await service.refreshSystemBattery();
    assert.equal(service.selected.left, 66);
    assert.equal(service.selected.right, 67);
    service.dispose(); batteryInfo = undefined; delete bluetooth.a2dp;
  });
  await test('Disconnect never turns the last system battery into 0%', async () => {
    let connectedList = ['paired'];
    let audioListener;
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => connectedList,
      on: (type, callback) => { audioListener = callback; } }) };
    batteryInfo = { batteryLevel: -1, leftEarBatteryLevel: 66, leftEarChargeState: 0,
      rightEarBatteryLevel: 67, rightEarChargeState: 0, boxBatteryLevel: 68, boxChargeState: 0 };
    const service = new PodsService(); await service.initialize({});
    await service.connect({}, { id: 'paired', name: 'My Pods', connected: true });
    await service.refreshSystemBattery();
    assert.equal(service.selected.left, 66); assert.ok(audioListener);
    connectedList = [];
    batteryInfo = { batteryLevel: 0, leftEarBatteryLevel: 0, leftEarChargeState: 0,
      rightEarBatteryLevel: 0, rightEarChargeState: 0, boxBatteryLevel: 0, boxChargeState: 0 };
    audioListener({ deviceId: 'paired', state: 0 }); await tick();
    assert.equal(service.paired[0].connected, false);
    assert.equal(service.selected.left, 66, 'disconnect must not write zero');
    await service.refreshSystemBattery(); await tick();
    assert.equal(service.selected.left, 66);
    assert.equal(new PodsView(service).system, undefined);
    service.dispose(); batteryInfo = undefined; delete bluetooth.a2dp;
  });
  await test('Explicit connect asks the system to restore the paired audio profile before opening AACP', async () => {
    profileConnects = [];
    const before = connectCallback;
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: false });
    assert.deepEqual(profileConnects, ['paired']);
    assert.equal(connectCallback, before, 'no SPP attempt before the audio link exists');
    assert.equal(service.phase, 'audio'); assert.equal(service.ready, false); service.dispose();
  });
  await test('A profile reconnect rejection is reported without starting the control channel', async () => {
    profileConnects = [];
    const saved = bluetooth.connection.connectAllowedProfiles;
    bluetooth.connection.connectAllowedProfiles = async id => { profileConnects.push(id); throw { code: 2900099 }; };
    const before = connectCallback;
    const service = new PodsService(); await service.connect({}, { id: 'paired', name: 'My Pods', connected: false });
    await tick();
    assert.deepEqual(profileConnects, ['paired']);
    assert.match(service.message, /无法连接系统蓝牙音频/);
    assert.equal(service.connecting, false);
    assert.equal(connectCallback, before);
    service.dispose(); bluetooth.connection.connectAllowedProfiles = saved;
  });
  await test('The audio-connected callback refreshes paired state and retries the control channel', async () => {
    let connectedList = [];
    let audioListener;
    bluetooth.a2dp = { createA2dpSrcProfile: () => ({ getConnectedDevices: () => connectedList,
      on: (type, callback) => { audioListener = callback; } }) };
    const saved = bluetooth.connection.connectAllowedProfiles;
    bluetooth.connection.connectAllowedProfiles = async () => {};
    const service = new PodsService(); let connectionNotices = 0;
    service.onConnected = () => { connectionNotices++; };
    await service.initialize({});
    await service.connect({}, { id: 'paired', name: 'AirPods', connected: false });
    assert.equal(service.phase, 'audio'); assert.ok(audioListener);
    connectedList = ['paired'];
    audioListener({ state: 2, deviceId: 'paired' });
    await tick(); await tick(); await tick();
    assert.ok(connectCallback, 'a2dp connected should trigger the AACP attempt');
    assert.equal(service.phase, 'socket');
    assert.equal(connectionNotices, 2, 'audio connect and the connected retry both notify the hook');
    service.dispose(); delete bluetooth.a2dp; bluetooth.connection.connectAllowedProfiles = saved;
  });
  await test('AACP ready and an already-connected attempt notify the popup hook', async () => {
    let notices = 0;
    const service = new PodsService(); service.onConnected = () => { notices++; };
    await service.connect({}, { id: 'paired', name: 'My Pods' });
    assert.equal(notices, 1);
    connectCallback(null, 8);
    readCallback(Aacp.control(13, 2).buffer);
    assert.equal(notices, 2);
    readCallback(Aacp.control(13, 3).buffer);
    assert.equal(notices, 2, 'later reports do not re-notify an already-ready session');
    service.dispose();
  });
  await test('A broadcast model hint supplies the paired artwork when no model was saved', async () => {
    const service = new PodsService();
    const hint = new PodState(); hint.id = 'ble-hint'; hint.source = 'broadcast'; hint.model = 0x3620;
    service.select(hint);
    await service.connect({}, { id: 'paired', name: 'My Pods' });
    assert.equal(service.selected.model, 0x3620);
    assert.equal(service.selected.single, false);
    service.dispose();
  });
  await test('Choosing a model without a selected device is saved for the last paired device', async () => {
    const service = new PodsService(); await service.initialize({});
    await service.connect({}, { id: 'paired', name: 'My Pods' });
    service.disconnect(); service.selected = new PodState();
    await service.setModel(0x2420);
    await service.connect({}, { id: 'paired', name: 'My Pods' });
    assert.equal(service.selected.model, 0x2420);
    service.dispose();
  });
  console.log(`\n${count} tests passed`);
})().catch(error => { console.error(error); process.exitCode = 1; });
