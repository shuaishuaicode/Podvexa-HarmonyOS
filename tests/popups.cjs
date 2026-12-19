const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('../CloudProgram/node_modules/typescript');
const root = path.resolve(__dirname,'../Application/entry/src/main/ets');
const stores = new Map(); const state = new Map(); const timers = new Map(); let timerId=0;
global.$r = name=>name;
global.AppStorage = {has:k=>state.has(k),get:k=>state.get(k),set:(k,v)=>{state.set(k,v);return true},setOrCreate:(k,v)=>{state.set(k,v);return true}};
global.canIUse=()=>true;
let storageSupported=true;let notificationEnabled=true;let wants=[];let published=[];let formUpdates=[];let pairedIds=[];let bound=new Map();let partnerSupported=true;
let scanCallback;let scans=0,stops=0,bgStarts=0,bgStops=0,notices=0;let backgroundReject=false;
let a2dpConnected=[];let systemBattery={batteryLevel:-1,leftEarBatteryLevel:-1,rightEarBatteryLevel:-1,boxBatteryLevel:-1,leftEarChargeState:0,rightEarChargeState:0,boxChargeState:0};
const taskCallbacks=new Map();
const preference=name=>{if(!stores.has(name))stores.set(name,new Map());const map=stores.get(name);return{putSync:(k,v)=>map.set(k,v),flushSync:()=>{},getSync:(k,d)=>map.has(k)?map.get(k):d,put:async(k,v)=>map.set(k,v),delete:async k=>map.delete(k),flush:async()=>{}}};
const mocks={
 '@kit.ArkData':{preferences:{StorageType:{GSKV:1},isStorageTypeSupported:()=>storageSupported,getPreferences:async(_,o)=>preference(o.name),getPreferencesSync:(_,o)=>{if(o.name.endsWith('_gskv_v1'))assert.equal(o.storageType,1);return preference(o.name)},removePreferencesFromCacheSync:()=>{}}},
 '@kit.AbilityKit':{abilityAccessCtrl:{createAtManager:()=>({requestPermissionsFromUser:async()=>({authResults:[0]})})},wantAgent:{OperationType:{START_ABILITY:0},WantAgentFlags:{UPDATE_PRESENT_FLAG:1},getWantAgent:async options=>{wants.push(options);return {test:true}}}},
 '@kit.ConnectivityKit':{access:{BluetoothState:{STATE_ON:2},getState:()=>2,on(){},off(){}},common:{BluetoothAddressType:{VIRTUAL:1}},partnerAgent:{isPartnerAgentSupported:()=>partnerSupported,isDeviceBound:a=>bound.has(a.bluetoothAddress.address),isDeviceControlEnabled:()=>true,getBoundDevices:()=>[...bound.values()],bindDevice:async(a,d,b,n)=>{bound.set(a.bluetoothAddress.address,a);assert.equal(d.supportBleAdvertiser,false);assert.equal(b.supportTelephonyControl,false);assert.equal(n,'PodsPartnerAbility')},unbindDevice:async a=>{bound.delete(a.bluetoothAddress.address)}},PartnerAgentExtensionAbility:class{},connection:{getPairedDevices:()=>pairedIds,getRemoteDeviceBatteryInfo:async id=>{if(!a2dpConnected.includes(id))throw Error('not connected');return systemBattery},getRemoteDeviceName:()=> 'My Pods'},a2dp:{createA2dpSrcProfile:()=>({getConnectedDevices:()=>a2dpConnected})},ble:{ScanDuty:{SCAN_MODE_LOW_LATENCY:2},on:(_,cb)=>scanCallback=cb,off(){},startBLEScan(){scans++},stopBLEScan(){stops++}},socket:{}},
 '@kit.NotificationKit':{notificationManager:{isNotificationEnabled:async()=>notificationEnabled,requestEnableNotification:async()=>{},publish:async n=>{notices++;published.push(n)},cancel:async()=>{},SlotType:{SERVICE_INFORMATION:2},ContentType:{NOTIFICATION_CONTENT_BASIC_TEXT:0}}},
 '@kit.BackgroundTasksKit':{backgroundTaskManager:{BackgroundMode:{BLUETOOTH_INTERACTION:5},on:(name,cb)=>taskCallbacks.set(name,cb),off:name=>taskCallbacks.delete(name),startBackgroundRunning:async()=>{bgStarts++;if(backgroundReject)throw Error('system refused')},stopBackgroundRunning:async()=>{bgStops++}}}
};
mocks['@kit.FormKit']={formBindingData:{createFormBindingData:data=>({data})},formProvider:{updateForm:async(id,data)=>{formUpdates.push({id,...data});if(id==='404')throw Error('removed')}},formInfo:{FormParam:{IDENTITY_KEY:'formId'},FormState:{READY:0}},FormExtensionAbility:class{}};
const cache=new Map();
function load(file){file=path.resolve(file);if(cache.has(file))return cache.get(file).exports;const m={exports:{}};cache.set(file,m);
const js=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2021,module:ts.ModuleKind.CommonJS}}).outputText;
new Function('require','module','exports','setInterval','clearInterval','setTimeout','clearTimeout',js)(s=>s.startsWith('.')?load(path.resolve(path.dirname(file),s+'.ets')):(mocks[s]||{}),m,m.exports,(fn,ms)=>{timers.set(++timerId,{fn,ms});return timerId},id=>timers.delete(id),(fn,ms)=>{timers.set(++timerId,{fn,ms});return timerId},id=>timers.delete(id));return m.exports;}
const {PodState}=load(root+'/model/Pods.ets');
const {PopupEngine}=load(root+'/popup/PopupEngine.ets');
const {PopupSkins}=load(root+'/popup/PopupSkins.ets');
const {PodArtwork}=load(root+'/popup/PodArtwork.ets');
const {PopupRuntime}=load(root+'/popup/PopupRuntime.ets');
const {PrivacyConsent}=load(root+'/account/PrivacyConsent.ets');
const {Continuity}=load(root+'/protocol/Continuity.ets');
const {DisplayStore,DisplaySnapshot,batteryText}=load(root+'/display/DisplayStore.ets');
const {DisplayRuntime}=load(root+'/display/DisplayRuntime.ets');
const {DisplayEntry}=load(root+'/display/DisplayEntry.ets');
const {PodsNotifications}=load(root+'/display/PodsNotifications.ets');
const {PartnerReminders}=load(root+'/display/PartnerReminders.ets');
const PodsFormAbility=load(root+'/widget/PodsFormAbility.ets').default;
const PodsPartnerAbility=load(root+'/display/PodsPartnerAbility.ets').default;
function pod(lid='已打开',now=1000,id='mine'){const p=new PodState();p.id=id;p.name='AirPods Pro';p.model=0x1420;p.seenAt=now;p.lid=lid;return p;}
let count=0;async function test(name,fn){await fn();count++;console.log('PASS '+name)}
const flush=async()=>{for(let i=0;i<100;i++)await Promise.resolve()};
(async()=>{
 await test('All 11 original skin IDs, resources, radii and battery variants are present',()=>{
  assert.equal(PopupSkins.all.length,11);assert.equal(new Set(PopupSkins.all.map(s=>s.id)).size,11);
  assert.deepEqual(PopupSkins.all.map(s=>s.id.split('.')[1]),['mint','midnight','cream','apple','dark','dragon','radar','red','kitten','cyber','ink']);
  assert.deepEqual(new Set(PopupSkins.all.map(s=>s.batteryStyle)),new Set(['BAR','PILL','RING']));
  for(const s of PopupSkins.all){assert.match(s.surface,/^#[A-F0-9]{6}$/);assert.ok(s.radius>=12&&s.radius<=36);
   for(const resource of [s.decoration,s.background].filter(Boolean)){const stem=resource.split('.').at(-1);assert.ok(['svg','png'].some(ext=>fs.existsSync(path.resolve(root,'../resources/base/media',stem+'.'+ext)))||['svg','png'].some(ext=>fs.existsSync(path.resolve(root,'../../resources/base/media',stem+'.'+ext))),resource);}}
  assert.equal(PopupSkins.resolve('bad').id,PopupSkins.DEFAULT_ID);assert.equal(PopupSkins.resolve('douya.kitten.v1').scale,.68);
 });
 await test('Model artwork follows CAPod for popup heroes and widget icons',()=>{
  assert.equal(PodArtwork.popup(0x3620),'app.media.popup_airpods_gen5_buds');
  assert.equal(PodArtwork.device(0x3620),'app.media.device_airpods_gen4anc_both');
  assert.equal(PodArtwork.popup(0x3020),'app.media.popup_airpods_gen5_buds');
  assert.equal(PodArtwork.popup(0x2420),'app.media.popup_airpods_pro_buds');
  assert.equal(PodArtwork.device(0x2420),'app.media.device_airpods_pro2_both');
  assert.equal(PodArtwork.popup(0x1b20),'app.media.device_airpods_gen4anc_both');
  assert.equal(PodArtwork.device(0x1320),'app.media.device_airpods_gen3_both');
  assert.equal(PodArtwork.device(0x1920),'app.media.device_airpods_gen3_both');
  assert.equal(PodArtwork.device(0x0f20),'app.media.device_airpods_gen1_both');
  assert.equal(PodArtwork.popup(0x2d20),'app.media.device_airpods_max');
  assert.equal(PodArtwork.device(0x0a20),'app.media.device_airpods_max');
  assert.equal(PodArtwork.popup(0),'app.media.device_earbuds_generic_both');
  assert.equal(PodArtwork.device(0),'app.media.device_earbuds_generic_both');
 });
 await test('First fresh OPEN shows without needing a CLOSED predecessor',()=>{const e=new PopupEngine();assert.equal(e.accept(pod(),'mine',1000).action,'show')});
 await test('Repeated OPEN updates content without redisplaying',()=>{const e=new PopupEngine();e.accept(pod(),'mine',1000);assert.equal(e.accept(pod('已打开',2000),'mine',2000).action,'update')});
 await test('CLOSED hides and resets the 10 second cooldown',()=>{const e=new PopupEngine();e.accept(pod(),'mine',1000);assert.equal(e.accept(pod('已关闭',1500),'mine',1500).action,'hide');assert.equal(e.accept(pod('已打开',2000),'mine',2000).action,'show')});
 await test('UNKNOWN hides without extending or resetting cooldown',()=>{const e=new PopupEngine();e.accept(pod(),'mine',1000);assert.equal(e.accept(pod('未知',1500),'mine',1500).action,'hide');assert.equal(e.accept(pod('已打开',2000),'mine',2000).action,'none');e.tick(9000);assert.equal(e.accept(pod('已打开',11000),'mine',11000).action,'show')});
 await test('Stale OPEN is hidden after four seconds and old/future frames cannot show',()=>{const e=new PopupEngine();e.accept(pod(),'mine',1000);assert.equal(e.tick(5000).action,'none');assert.equal(e.tick(5001).action,'hide');assert.equal(e.accept(pod('已打开',1000),'mine',6000).action,'none');assert.equal(e.accept(pod('已打开',9000),'mine',6000).action,'none')});
 await test('Manual dismissal is not undone by identical live frames',()=>{const e=new PopupEngine();e.accept(pod(),'mine',1000);e.dismiss();assert.equal(e.accept(pod('已打开',2000),'mine',2000).action,'none')});
 await test('Other devices and single headsets cannot trigger a case popup',()=>{const e=new PopupEngine();assert.equal(e.accept(pod('已打开',1000,'stranger'),'mine',1000).action,'none');const p=pod();p.single=true;assert.equal(e.accept(p,'mine',1000).action,'none')});

 await test('Desktop widget is empty before privacy consent',()=>{
   assert.equal(DisplayStore.read({}).enabled,false);assert.equal(DisplayStore.data(DisplayStore.read({})).left,'—');
 });
 await test('Unsupported shared storage stays empty and cannot fall back to unsafe XML',()=>{
   storageSupported=false;
   try {assert.equal(DisplayStore.read({}).enabled,false);assert.throws(()=>DisplayStore.save({},new DisplaySnapshot()),/共享存储/);}
   finally {storageSupported=true;}
 });
 await test('Widget and notification routes support direct and encoded Wants, reject malformed params',()=>{
   assert.equal(DisplayEntry.shouldOpen({parameters:{showPopup:true}}),true);
   assert.equal(DisplayEntry.shouldOpen({parameters:{params:JSON.stringify({showPopup:true,displayEntry:'widget'})}}),true);
   for(const parameters of [{},{params:'{'},{params:'null'},{params:JSON.stringify({showPopup:true,displayEntry:'unknown'})}])assert.equal(DisplayEntry.shouldOpen({parameters}),false);
 });
 await test('Unknown battery never renders as zero or out-of-range percentages',()=>{
   for(const level of [-1,101,NaN,undefined,null])assert.equal(batteryText(level),'—');
   assert.equal(batteryText(0),'0%');assert.equal(batteryText(80,true),'ϟ 80%');
 });
 await test('Privacy prevents popup runtime and scan initialization',async()=>{await PrivacyConsent.initialize({});await PopupRuntime.initialize({});assert.equal(scans,0);await assert.rejects(PopupRuntime.startBackground(),/隐私/);await PrivacyConsent.accept()});
 let selected;
 await test('Explicit target selection and real BLE report activate the inline card',async()=>{
  await PopupRuntime.initialize({});const hex=require('./capod-fixtures.json')[0].hex;
  selected=Continuity.decodeManufacturer(new Uint8Array(Buffer.from(hex,'hex')),'mine',-50);
  PopupRuntime.pods.selected=selected;PopupRuntime.pods.devices=[selected];await PopupRuntime.useSelected();
  selected.seenAt=Date.now();PopupRuntime.pods.onAdvertisement(selected);assert.equal(state.get('popupVisible'),true);assert.equal(state.get('popupPod').left,80);
 });
 await test('All skins can be persisted by stable ID',async()=>{for(const skin of PopupSkins.all){await PopupRuntime.setSkin(skin.id);assert.equal(state.get('popupSkinId'),skin.id)}});
 await test('Background scanning requires a real ready connection',async()=>{await assert.rejects(PopupRuntime.startBackground(),/有效连接/);assert.equal(bgStarts,0)});
 await test('Native task rejection leaves no persistent scan or running UI state',async()=>{PopupRuntime.pods.ready=true;backgroundReject=true;await assert.rejects(PopupRuntime.startBackground(),/未开启/);backgroundReject=false;assert.equal(PopupRuntime.backgroundRunning,false);assert.equal(state.get('popupBackground'),false)});
 await test('Successful native task keeps scanning beyond the manual 30 second scan window',async()=>{PopupRuntime.pods.ready=true;await PopupRuntime.startBackground();assert.equal(PopupRuntime.backgroundRunning,true);assert.equal(state.get('popupBackground'),true);assert.ok(scans>0);assert.ok(![...timers.values()].some(t=>t.ms===30000));const before=stops;PopupRuntime.pods.stopScan();assert.equal(stops,before)});
 await test('Background open sends a system notification, never a fabricated connection state',async()=>{PopupRuntime.setForeground(false);selected.lid='已关闭';selected.seenAt=Date.now();PopupRuntime.pods.onAdvertisement(selected);const open=Object.assign(new PodState(),selected,{lid:'已打开',seenAt:Date.now()});PopupRuntime.pods.onAdvertisement(open);await flush();assert.equal(notices,1)});
 await test('Stop discovery ends an active background scan rather than only changing the label',async()=>{await PopupRuntime.stopDiscovery();assert.equal(PopupRuntime.pods.scanning,false);assert.equal(PopupRuntime.backgroundRunning,false);assert.equal(state.get('popupBackground'),false);assert.equal(taskCallbacks.size,0);assert.ok(bgStops>0);assert.equal(PopupRuntime.pods.message,'扫描已停止')});
 await test('System task cancellation ends scanning and releases background connections and listeners',async()=>{PopupRuntime.pods.ready=true;await PopupRuntime.startBackground();taskCallbacks.get('continuousTaskCancel')({reason:0});assert.equal(PopupRuntime.backgroundRunning,false);assert.equal(state.get('popupBackground'),false);assert.equal(state.get('popupVisible'),false);assert.equal(PopupRuntime.pods.ready,false);assert.equal(taskCallbacks.size,0)});

 await test('A manually opened card survives stale auto-dismiss and refreshes from actual data',async()=>{
   PopupRuntime.showCurrent();assert.equal(state.get('popupManual'),true);assert.equal(state.get('popupVisible'),true);
   PopupRuntime.handle({action:'hide'});assert.equal(state.get('popupVisible'),true);
   const p=Object.assign(new PodState(),selected,{left:70,leftCharging:false,batteryAt:Date.now()});DisplayRuntime.capture(p,'蓝牙广播');
   assert.equal(state.get('popupPod').left,70);PopupRuntime.dismiss();assert.equal(state.get('popupVisible'),false);
 });
 await test('Widget data survives process-style storage reads, preserves skin and timestamp',async()=>{
   await PopupRuntime.setSkin('douya.midnight.v1');DisplayRuntime.flush(true);await flush();
   const saved=DisplayStore.read({});const data=DisplayStore.data(saved);
   assert.equal(saved.pod.id,selected.id);assert.equal(data.skinId,'douya.midnight.v1');assert.equal(data.left,'70%');assert.match(data.syncText,/上次同步/);
 });
 await test('A policy version change invalidates a saved cross-process snapshot',()=>{
   const saved=DisplayRuntime.get();const outdated=JSON.parse(JSON.stringify(saved));outdated.policyVersion=1;DisplayStore.save({},outdated);
   assert.equal(DisplayStore.read({}).enabled,false);DisplayStore.save({},saved);
 });
 await test('Throttled battery writes eventually persist the latest observation without inventing a timestamp',()=>{
   DisplayRuntime.flush(true);const before=DisplayStore.read({});const realNow=Date.now;const time=Date.now();
   const latest=Object.assign(new PodState(),before.pod,{right:50,batteryAt:time+1000});DisplayRuntime.capture(latest,before.source);
   assert.equal(DisplayStore.read({}).pod.right,before.pod.right);
   try {Date.now=()=>time+6000;DisplayRuntime.flush();assert.equal(DisplayStore.read({}).pod.right,50);assert.equal(DisplayStore.read({}).pod.batteryAt,time+1000);}
   finally {Date.now=realNow;DisplayRuntime.flush(true);}
 });
 await test('Form lifecycle preserves large string IDs and updates remaining forms after one is removed',async()=>{
   await flush();const ability=new PodsFormAbility();ability.context={};const id='9007199254740993123';
   const initial=ability.onAddForm({parameters:{formId:id}});assert.equal(initial.data.left,'70%');
   DisplayStore.rememberForm({},'404',true);DisplayStore.rememberForm({},'not-a-form',true);assert.deepEqual(DisplayStore.formIds({}),[id,'404']);
   formUpdates=[];await DisplayStore.updateForms({},DisplayRuntime.get());assert.equal(formUpdates.length,2);
   ability.onRemoveForm(id);assert.deepEqual(DisplayStore.formIds({}),['404']);ability.onRemoveForm('404');
 });
 await test('Disabled notifications and expired async work never publish',async()=>{
   let previous=notices;notificationEnabled=false;await PodsNotifications.publish({},DisplayRuntime.get(),false,'Pods');assert.equal(notices,previous);
   await assert.rejects(PodsNotifications.enable({}),/允许/);notificationEnabled=true;
   await PodsNotifications.publish({},DisplayRuntime.get(),true,'Pods',()=>false);assert.equal(notices,previous);
 });
 await test('Partner binding requires support, a ready paired device and reported media controls',async()=>{
   const pods=PopupRuntime.pods;pods.selected=Object.assign(new PodState(),{id:'paired-mine',name:'My Pods'});pods.ready=true;
   partnerSupported=false;await assert.rejects(PartnerReminders.enable({},pods),/不支持/);partnerSupported=true;
   await assert.rejects(PartnerReminders.enable({},pods),/已配对/);pairedIds=['paired-mine'];
   await assert.rejects(PartnerReminders.enable({},pods),/音量控制/);pods.settings.set(0x26,1);
   await PartnerReminders.enable({},pods);assert.equal(bound.size,1);assert.equal([...bound.values()][0].bluetoothAddress.addressType,1);
 });
 await test('Partner callback ignores strangers, debounces reconnects and never claims an open lid',async()=>{
   const ability=new PodsPartnerAbility();ability.context={};let previous=notices;
   await ability.discovered(PartnerReminders.address('stranger'));assert.equal(notices,previous);
   await ability.discovered(PartnerReminders.address('paired-mine'));assert.equal(notices,previous+1);
   const notice=published.at(-1);assert.equal(notice.content.normal.title,'发现 My Pods');assert.doesNotMatch(notice.content.normal.text,/70%|开盖|已连接/);
   assert.equal(wants.at(-1).wants[0].parameters.showPopup,true);
   await ability.discovered(PartnerReminders.address('paired-mine'));assert.equal(notices,previous+1);
   ability.onDestroyWithReason(0);await ability.discovered(PartnerReminders.address('paired-mine'));assert.equal(notices,previous+1);
 });

 await test('An in-app connection opens the battery card once for the connected pod',async()=>{
   PopupRuntime.setForeground(true);PopupRuntime.dismiss();
   const connectedPod=Object.assign(new PodState(),selected,{id:'paired-connected',left:70,right:72,caseBattery:73,batteryAt:Date.now(),seenAt:Date.now()});
   PopupRuntime.connected(connectedPod);
   assert.equal(state.get('popupVisible'),true);
   assert.equal(state.get('popupPod').id,'paired-connected');
   assert.equal(state.get('displaySource'),'耳机连接');
   PopupRuntime.dismiss();
   PopupRuntime.connected(connectedPod);
   assert.equal(state.get('popupVisible'),false,'duplicate connection callbacks within the debounce window do not reopen the popup');
   PopupRuntime.setForeground(false);
 });
 await test('The connection popup closes itself after a short preview window',async()=>{
   PopupRuntime.setForeground(true);PopupRuntime.dismiss();
   const autoPod=Object.assign(new PodState(),selected,{id:'paired-autoclose',left:70,right:72,caseBattery:73,batteryAt:Date.now(),seenAt:Date.now()});
   PopupRuntime.connected(autoPod);
   assert.equal(state.get('popupVisible'),true);
   const autoTimer=[...timers.values()].filter(t=>t.ms===3000).at(-1);
   assert.ok(autoTimer,'the connection popup needs an auto-close timer');
   autoTimer.fn();
   assert.equal(state.get('popupVisible'),false);
   PopupRuntime.setForeground(false);
 });

 await test('Connected popup waits for the late case battery before starting its 3s auto close',async()=>{
   PopupRuntime.setForeground(true);PopupRuntime.dismiss();
   const partial=Object.assign(new PodState(),selected,{id:'paired-late-batt',left:70,right:72,caseBattery:-1,batteryAt:Date.now(),seenAt:Date.now(),single:false});
   PopupRuntime.connected(partial);
   assert.equal(state.get('popupVisible'),true);
   assert.equal([...timers.values()].filter(t=>t.ms===3000).length,0,'no 3s countdown before case battery is known');
   const poll=[...timers.values()].filter(t=>t.ms===500).at(-1);assert.ok(poll,'poll for the delayed battery');
   const full=Object.assign(new PodState(),partial,{caseBattery:77,batteryAt:Date.now()});
   DisplayRuntime.capture(full,'系统蓝牙');assert.equal(state.get('popupPod').caseBattery,77);
   poll.fn();const close=[...timers.values()].filter(t=>t.ms===3000).at(-1);assert.ok(close);
   close.fn();assert.equal(state.get('popupVisible'),false);
   PopupRuntime.setForeground(false);
 });
 await test('Stay-open keeps the connected popup visible until the user closes it',async()=>{
   PopupRuntime.setForeground(true);PopupRuntime.dismiss();
   state.set('popupStayOpen',true);
   const stayPod=Object.assign(new PodState(),selected,{id:'paired-stay-open',left:70,right:72,caseBattery:73,batteryAt:Date.now(),seenAt:Date.now()});
   const before=[...timers.values()].filter(t=>t.ms===3000).length;
   PopupRuntime.connected(stayPod);
   assert.equal(state.get('popupVisible'),true);
   assert.equal([...timers.values()].filter(t=>t.ms===3000).length,before,'no 3s auto-close when stay-open is on');
   PopupRuntime.dismiss();assert.equal(state.get('popupVisible'),false);
   state.set('popupStayOpen',false);PopupRuntime.setForeground(false);
 });
 await test('Battery source label says system Bluetooth until an AACP report is actually available',()=>{
   const before=PopupRuntime.pods.selected;const beforeDevices=PopupRuntime.pods.devices;const beforeReady=PopupRuntime.pods.ready;
   const beforePopupPod=state.get('popupPod');const beforeManual=state.get('popupManual');const beforeTarget=PopupRuntime.target;
   PopupRuntime.target=new PodState();
   const sourcePod=Object.assign(new PodState(),before,{id:'source-system',source:'paired',left:70,right:70,caseBattery:70,batteryAt:Date.now(),seenAt:Date.now()});
   state.set('popupManual',true);state.set('popupPod',sourcePod);
   PopupRuntime.pods.selected=sourcePod;PopupRuntime.pods.devices=[];PopupRuntime.pods.ready=false;PopupRuntime.pods.onDisplayChange();
   assert.equal(state.get('displaySource'),'系统蓝牙');
   PopupRuntime.pods.ready=true;PopupRuntime.pods.selected=Object.assign(new PodState(),sourcePod,{source:'control'});PopupRuntime.pods.onDisplayChange();
   assert.equal(state.get('displaySource'),'耳机回报');
   PopupRuntime.pods.ready=beforeReady;PopupRuntime.pods.selected=before;PopupRuntime.pods.devices=beforeDevices;
   state.set('popupPod',beforePopupPod);state.set('popupManual',beforeManual);PopupRuntime.target=beforeTarget;
 });
 await test('Widget form update reads left/right/case battery from the connected system Bluetooth device',async()=>{
   await flush();
   const saved=DisplayStore.read({});assert.equal(saved.enabled,true);
   saved.pod.id='paired-widget-batt';saved.pod.left=-1;saved.pod.right=-1;saved.pod.caseBattery=-1;saved.pod.batteryAt=0;
   DisplayStore.save({},saved);
   a2dpConnected=['paired-widget-batt'];
   systemBattery={batteryLevel:60,leftEarBatteryLevel:55,rightEarBatteryLevel:66,boxBatteryLevel:77,leftEarChargeState:0,rightEarChargeState:1,boxChargeState:3};
   formUpdates=[];const ability=new PodsFormAbility();ability.context={};
   ability.onUpdateForm('9007199254740993123');await flush();
   const refreshed=DisplayStore.read({});
   assert.equal(refreshed.pod.left,55);assert.equal(refreshed.pod.right,66);assert.equal(refreshed.pod.caseBattery,77);
   assert.equal(refreshed.pod.rightCharging,true);assert.equal(refreshed.pod.caseCharging,true);assert.ok(refreshed.pod.batteryAt>0);
   assert.equal(formUpdates.at(-1).data.left,'55%');assert.equal(formUpdates.at(-1).data.right,'ϟ 66%');assert.equal(formUpdates.at(-1).data.caseBattery,'ϟ 77%');
   a2dpConnected=[];systemBattery={batteryLevel:-1,leftEarBatteryLevel:-1,rightEarBatteryLevel:-1,boxBatteryLevel:-1,leftEarChargeState:0,rightEarChargeState:0,boxChargeState:0};
 });
 await test('Privacy withdrawal clears persisted widget battery and disables Partner reminders',async()=>{
   DisplayStore.rememberForm({},'123',true);await PopupRuntime.revokeDisplays();await flush();
   assert.equal(bound.size,0);assert.equal(DisplayStore.read({}).enabled,false);assert.equal(formUpdates.at(-1).data.left,'—');
   assert.equal(state.get('popupVisible'),false);assert.equal(state.get('popupPod').id,'');
   await PrivacyConsent.revoke();let previous=notices;const ability=new PodsPartnerAbility();ability.context={};
   await ability.discovered(PartnerReminders.address('paired-mine'));assert.equal(notices,previous);
 });
 await test('Shutdown removes scan, callbacks and ticker for privacy withdrawal',async()=>{PopupRuntime.shutdown();await flush();assert.equal(PopupRuntime.backgroundRunning,false);assert.equal(taskCallbacks.size,0);assert.equal(timers.size,0)});
 console.log(`\n${count} popup tests passed`);
})().catch(e=>{console.error(e);process.exitCode=1});
