// Tests production ArkTS using native-API doubles. No network or SMS is sent.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const ts = require('../CloudProgram/node_modules/typescript');
const root = path.resolve(__dirname, '../Application/entry/src/main/ets');
const preferenceData = new Map(); let flushFails = false;
const preference = { getSync: (k, d) => preferenceData.has(k) ? preferenceData.get(k) : d,
  put: async (k, v) => preferenceData.set(k, v), delete: async k => preferenceData.delete(k),
  flush: async () => { if (flushFails) { flushFails = false; throw Error('disk unavailable'); } } };
const assetData = new Map(); let lastAttributes; let assetFail = false;
const asset = { Tag: { ALIAS: 1, SECRET: 2, RETURN_TYPE: 3, ACCESSIBILITY: 4, SYNC_TYPE: 5, IS_PERSISTENT: 6, CONFLICT_RESOLUTION: 7 },
  ReturnType: { ALL: 0 }, Accessibility: { DEVICE_UNLOCKED: 2 }, SyncType: { NEVER: 0 }, ConflictResolution: { OVERWRITE: 0 }, ErrorCode: { NOT_FOUND: 24000002 },
  add: async attributes => { if (attributes.has(asset.Tag.IS_PERSISTENT)) throw Object.assign(Error("The caller doesn't have the permission."), { code: 201 }); if (assetFail) throw Error('secure storage unavailable'); lastAttributes = attributes; assetData.set('secret', attributes.get(2)); },
  query: async () => { if (!assetData.has('secret')) throw Object.assign(Error('not found'), {code:24000002}); return [new Map([[2,assetData.get('secret')]])]; },
  remove: async () => { assetData.clear(); }
};
const util = {
  TextEncoder: class { encodeInto(s) { return new Uint8Array(Buffer.from(s)); } },
  TextDecoder: class { constructor(encoding = 'utf-8', options) { this.decoder = new TextDecoder(encoding, options); } decodeToString(b) { return this.decoder.decode(b); } },
  Base64Helper: class { decodeSync(s) { return new Uint8Array(Buffer.from(s, 'base64')); } }
};
const cryptoFramework = { CryptoMode: { DECRYPT_MODE: 1 },
  createSymKeyGenerator: alg => { assert.equal(alg,'AES128'); return { convertKey: async blob => blob.data }; },
  createCipher: alg => { assert.equal(alg,'AES128|CBC|PKCS7'); let decipher; return {
    init: async (mode,key,iv) => { assert.equal(mode,1); decipher = crypto.createDecipheriv('aes-128-cbc',key,iv.iv.data); },
    doFinal: async blob => ({ data: new Uint8Array(Buffer.concat([decipher.update(blob.data),decipher.final()])) })
  }; }
};
const calls = []; let responseBody; let httpStatus = 200; let networkFail = false; let pendingResolve;
const http = { RequestMethod: {POST:'POST'}, HttpDataType: {STRING:1}, createHttp: () => ({ destroy() {},
  request: async (url, options) => { calls.push({url,options});
    if (networkFail) throw Object.assign(Error('offline'), {code:2300006});
    if (responseBody === 'pending') return await new Promise(resolve => { pendingResolve = resolve; });
    return { responseCode:httpStatus, result: typeof responseBody === 'string' ? responseBody : JSON.stringify(responseBody) };
  } }) };
let bluetoothCalls = 0;
const mocks = {
  '@kit.ArkData': {preferences:{getPreferences:async()=>preference}}, '@kit.AssetStoreKit':{asset},
  '@kit.ArkTS':{util}, '@kit.CryptoArchitectureKit':{cryptoFramework}, '@kit.NetworkKit':{http},
  '@kit.ConnectivityKit':{access:{on(){bluetoothCalls++;}}}
};
globalThis.$r = name => ({ id: name });
const cache = new Map();
function load(file) {
  file = path.resolve(file); if (cache.has(file)) return cache.get(file).exports;
  const module={exports:{}};cache.set(file,module);
  const output=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2021,module:ts.ModuleKind.CommonJS}}).outputText;
  const req=spec=>spec.startsWith('.')?load(path.resolve(path.dirname(file),spec+'.ets')):(mocks[spec]||{});
  new Function('require','module','exports',output)(req,module,module.exports);return module.exports;
}
const {PrivacyConsent}=load(root+'/account/PrivacyConsent.ets');
const {AccountConfig}=load(root+'/account/AccountConfig.ets');
const {AuthCodec,AuthFailure}=load(root+'/account/AuthCodec.ets');
const {AuthApi}=load(root+'/account/AuthApi.ets');
const {AuthStore}=load(root+'/account/AuthStore.ets');
const {PopupCatalogApi}=load(root+'/popup/PopupCatalogApi.ets');
const {NoticeApi}=load(root+'/notice/NoticeApi.ets');
const {ACCOUNT_DELETION_EMAIL,ACCOUNT_DELETION_SUBJECT,accountDeletionBody,accountDeletionMailUri,deletionCopyText}=load(root+'/account/AccountDeletionRequest.ets');
const {AuthService}=load(root+'/account/AuthService.ets');
const {PodsService}=load(root+'/services/PodsService.ets');
let count=0;
const user={id:123,token:'test-token-not-real',mobile:'13800000000',username:'fixture',nickname:'测试账号',expiretime:Math.floor(Date.now()/1000)+3600};
const success=()=>({code:1,msg:'OK',data:{userinfo:{...user}}});
async function test(name,fn){await fn();count++;console.log('PASS '+name);}
(async()=>{
 await test('Consent defaults closed and blocks all account / Bluetooth work',async()=>{
   await PrivacyConsent.initialize({});assert.equal(PrivacyConsent.isAccepted(),false);
   await new PodsService().initialize({});assert.equal(bluetoothCalls,0);
   await assert.rejects(new AuthApi().request('users/login',[]),/隐私/);assert.equal(calls.length,0);
 });
 await test('Failure to persist consent does not accept the policy',async()=>{
   flushFails=true;await assert.rejects(PrivacyConsent.accept(),/保存/);assert.equal(PrivacyConsent.isAccepted(),false);assert.equal(preferenceData.has('version'),false);
 });
 await test('Saved consent restores only for the current policy version',async()=>{
   await PrivacyConsent.accept();assert.equal(preferenceData.get('version'),AccountConfig.POLICY_VERSION);
   await PrivacyConsent.initialize({});assert.equal(PrivacyConsent.isAccepted(),true);
   preferenceData.set('version',1);await PrivacyConsent.initialize({});assert.equal(PrivacyConsent.isAccepted(),false);await PrivacyConsent.accept();
 });
 await test('Server encrypted JSON is decrypted with the CAPod response format',async()=>{
   const key='1234567890abcdef';const cipher=crypto.createCipheriv('aes-128-cbc',Buffer.from(key),Buffer.from(key));
   const encrypted=Buffer.concat([cipher.update(JSON.stringify(success()),'utf8'),cipher.final()]).toString('base64');
   const envelope=await AuthCodec.decode(JSON.stringify(key+encrypted));assert.equal(AuthCodec.user(envelope.data).nickname,'测试账号');
 });
 await test('Malformed and oversized responses are rejected',async()=>{
   for(const body of ['null','[]','{"code":"1"}','"not-encrypted"','x'.repeat(262145)]) await assert.rejects(AuthCodec.decode(body),/响应/);
 });
 await test('Invalid / expired tokens cannot become a session',async()=>{
   for(const invalid of [{...user,id:0},{...user,token:''},{...user,token:'a\r\nb'},{...user,expiretime:1},{...user,expiretime:'invalid'}]) assert.throws(()=>AuthCodec.user({userinfo:invalid}));
 });
 await test('Login and SMS require unchecked-by-default explicit agreement',async()=>{
   const service=new AuthService();const before=calls.length;
   await service.submit(false,'fixture','pass123','','',false);await service.sendCode('13800000000',false);
   assert.equal(calls.length,before);assert.match(service.view.feedback,/同意/);
 });
 await test('Registration validation rejects phone, code and mismatched passwords',async()=>{
   assert.match(AuthCodec.validate(true,'12','pass123','pass123','123456',true),/手机号/);
   assert.match(AuthCodec.validate(true,'13800000000','pass123','pass124','123456',true),/不一致/);
   assert.match(AuthCodec.validate(true,'13800000000','pass123','pass123','',true),/验证码/);
 });
 await test('Login uses HTTPS form fields and persists only a secure session',async()=>{
   responseBody=success();const service=new AuthService();await service.submit(false,' a+b@example.test ','p&=123','','',true);
   assert.equal(service.view.user.id,123);const call=calls.at(-1);assert.ok(call.url.endsWith('/users/login'));
   const fields=new URLSearchParams(call.options.extraData);assert.equal(fields.get('account'),'a+b@example.test');assert.equal(fields.get('password'),'p&=123');
   assert.equal(fields.get('login_platform'),'harmonyos');assert.equal(fields.get('login_channel'),'huawei');
   assert.equal(fields.get('app_id'),'10000');assert.equal(fields.get('apk_mark'),'lvdou-box-ui-6');assert.equal(call.options.maxRedirects,0);assert.equal(call.options.usingCache,false);
   assert.equal(lastAttributes.get(asset.Tag.SYNC_TYPE),0);assert.equal(lastAttributes.has(asset.Tag.IS_PERSISTENT),false);
   assert.equal(lastAttributes.get(asset.Tag.ACCESSIBILITY),2);assert.ok(!Buffer.from(assetData.get('secret')).toString().includes('p&=123'));
 });
 await test('Register posts phone and code using the Android service contract',async()=>{
   const service=new AuthService();await service.submit(true,'13800000000','pass123','pass123','654321',true);
   assert.equal(service.view.user.id,123);const call=calls.at(-1);assert.ok(call.url.endsWith('/users/register'));
   const fields=new URLSearchParams(call.options.extraData);assert.equal(fields.get('username'),fields.get('mobile'));assert.equal(fields.get('code'),'654321');
   assert.equal(fields.get('login_platform'),'harmonyos');assert.equal(fields.get('login_channel'),'huawei');
 });
 await test('SMS success enforces a 60 second cooldown without a second request',async()=>{
   responseBody={code:1};const service=new AuthService();await service.sendCode('13800000000',true);const before=calls.length;
   assert.ok(service.view.cooldownUntil>Date.now()+59000);await service.sendCode('13800000000',true);assert.equal(calls.length,before);
   const fields=new URLSearchParams(calls.at(-1).options.extraData);assert.equal(fields.get('event'),'register');assert.equal(fields.has('login_platform'),false);assert.equal(fields.has('login_channel'),false);
 });
 await test('Backend rejection is surfaced without creating a session',async()=>{
   responseBody={code:0,msg:'验证码错误'};const service=new AuthService();await service.submit(true,'13800000000','pass123','pass123','123456',true);
   assert.equal(service.view.user,undefined);assert.match(service.view.feedback,/验证码错误/);
 });
 await test('Expired stored credentials are deleted on restore',async()=>{
   assetData.set('secret',Buffer.from(JSON.stringify({...user,expiretime:1})));assert.equal(await AuthStore.load(),undefined);assert.equal(assetData.size,0);
 });
 await test('Restore validates the saved session with the server token header',async()=>{
   await AuthStore.save(user);responseBody=success();const service=new AuthService();await service.restore();
   assert.equal(service.view.user.id,123);assert.equal(calls.at(-1).options.header.token,user.token);
   assert.equal(new URLSearchParams(calls.at(-1).options.extraData).has('login_platform'),false);assert.ok(calls.at(-1).url.endsWith('/users/index'));
 });
 await test('Server 401 clears a previously saved session',async()=>{
   await AuthStore.save(user);httpStatus=401;const service=new AuthService();await service.restore();httpStatus=200;
   assert.equal(service.view.user,undefined);assert.equal(assetData.size,0);
 });
 await test('Offline logout still clears local credentials',async()=>{
   const service=new AuthService();service.view.user=user;await AuthStore.save(user);networkFail=true;await service.logout();networkFail=false;
   assert.equal(service.view.user,undefined);assert.equal(assetData.size,0);assert.match(service.view.feedback,/本机/);
 });
 await test('Secure storage failure cannot report successful login',async()=>{
   responseBody=success();assetFail=true;const service=new AuthService();await service.submit(false,'fixture','pass123','','',true);assetFail=false;
   assert.equal(service.view.user,undefined);assert.match(service.view.feedback,/安全保存/);
 });
 await test('Popup catalog maps backend names and excludes unknown assets without exposing hidden built-ins',async()=>{
   responseBody={code:1,data:{server_time:Math.floor(Date.now()/1000),items:[{product_id:'PVX-SKIN-00000006',skin_key:'douya.dragon.v1',name:'后台金龙',access_state:'free',price_cents:600,can_use:true,free_end:null},{product_id:'PVX-SKIN-00000090',skin_key:'future.v1',name:'新版',access_state:'free',price_cents:0,can_use:true,free_end:null}]}};
   const api=new PopupCatalogApi();const products=await api.load();assert.equal(products.length,2);assert.equal(products[1].name,'后台金龙');
   const fields=new URLSearchParams(calls.at(-1).options.extraData);assert.equal(fields.get('platform'),'harmonyos');assert.equal(fields.get('app_id'),'10000');assert.ok(calls.at(-1).url.endsWith('/skins/index'));
   assert.equal(api.canApply(products[1]),true);products[1].access_state='paid';assert.equal(api.canApply(products[1]),false);
   products[1].access_state='limited_free';products[1].free_end=Math.floor(Date.now()/1000)-1;assert.equal(api.canApply(products[1]),false);
   products[1].free_end=Math.floor(Date.now()/1000)+3600;assert.equal(api.canApply(products[1]),true);
   products[1].free_end=null;assert.equal(api.canApply(products[1]),true);assert.equal(api.label(products[1]),'限时免费');
   products[1].can_use=false;assert.equal(api.canApply(products[1]),false);
 });
 await test('Notice catalog maps wire fields and filters invalid or duplicate items',async()=>{
   responseBody={code:1,data:{server_time:1,items:[{id:'3',title:'公告A',content:'hello',updated_at:123},{id:'3',title:'重复',content:'x',updated_at:0},{id:'',title:'bad',content:'x'},{id:'4',title:'bad content',content:'x'.repeat(200001)},{id:'5',title:'公告B',content:'<p>hi</p>',updated_at:456}]}};
   const api=new NoticeApi();const items=await api.load();
   assert.equal(items.length,2);assert.equal(items[0].title,'公告A');assert.equal(items[0].updatedAt,123);assert.equal(items[1].id,'5');
   const fields=new URLSearchParams(calls.at(-1).options.extraData);assert.equal(fields.get('platform'),'harmonyos');
   assert.equal(fields.get('app_id'),'10000');assert.ok(calls.at(-1).url.endsWith('/notices/index'));
 });
 await test('Notice failures are rejected instead of showing fabricated announcements',async()=>{
   const api=new NoticeApi();responseBody={code:0,msg:'服务忙'};await assert.rejects(api.load(),/服务忙/);
   responseBody={code:1,data:null};await assert.rejects(api.load(),/格式/);
 });
 await test('Account deletion request carries account identifiers into the mailto flow',()=>{
   const user={id:42,mobile:'13800138000',username:'podfan',nickname:'',token:'x',expiretime:0};
   const body=accountDeletionBody(user);assert.match(body,/账号 ID：42/);assert.match(body,/13800138000/);assert.match(body,/podfan/);
   assert.ok(deletionCopyText(user).includes(ACCOUNT_DELETION_EMAIL));
   const uri=accountDeletionMailUri(user);assert.ok(uri.startsWith('mailto:'+ACCOUNT_DELETION_EMAIL+'?subject='));
   assert.ok(uri.includes(encodeURIComponent(ACCOUNT_DELETION_SUBJECT)));assert.ok(uri.includes(encodeURIComponent('账号 ID：42')));
   assert.match(accountDeletionBody(undefined),/补充账号 ID 或绑定手机号/);
 });
 await test('Cancelled login cannot restore a session after privacy revocation',async()=>{
   responseBody='pending';const service=new AuthService();const login=service.submit(false,'fixture','pass123','','',true);
   await Promise.resolve();await PrivacyConsent.revoke();await service.revoke();
   pendingResolve({responseCode:200,result:JSON.stringify(success())});await login;
   assert.equal(service.view.user,undefined);assert.equal(assetData.size,0);assert.equal(PrivacyConsent.isAccepted(),false);
 });
 console.log(`\n${count} account/privacy tests passed`);
})().catch(error=>{console.error(error);process.exitCode=1;});
