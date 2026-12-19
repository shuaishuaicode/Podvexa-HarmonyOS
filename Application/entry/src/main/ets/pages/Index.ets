// SPDX-License-Identifier: GPL-3.0-or-later
import { PopupRuntime } from '../popup/PopupRuntime';
import { PopupCard } from '../popup/PopupCard';
import { PopupSkins } from '../popup/PopupSkins';
import { PrivacyConsent } from '../account/PrivacyConsent';
import { AuthService, AccountView } from '../account/AuthService';
import { AccountPanel } from '../components/AccountPanel';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { PodsService, PodsView } from '../services/PodsService';
import { PodState, PairedPod, modelName, hasAnc, hasAdaptive } from '../model/Pods';
import { BatteryCell } from '../components/BatteryCell';
import { AppNotice, NoticeApi, NoticeStore } from '../notice/NoticeApi';

@Entry
@Component
struct Index {
  @State private view: PodsView = new PodsView();
  @State private section: number = 0;
  @State private aliasInput: string = '';
  @State private now: number = Date.now();
  @State private privacyLoaded: boolean = false;
  @State private privacyAccepted: boolean = false;
  @State private privacyBusy: boolean = false;
  @State private privacyError: string = '';
  @State private accountState: AccountView = new AccountView();
  @State private accountSheetOpen: boolean = false;
  private pendingTab: number = -1;
  @State private noticeItems: AppNotice[] = [];
  @State private noticeIndex: number = 0;
  private noticeApi: NoticeApi = new NoticeApi();
  private noticeGeneration: number = 0;
  private auth: AuthService = new AuthService();
  private timer: number = -1;
  private scroller: Scroller = new Scroller();
  @StorageLink('displaySource') private displaySource: string = '';
  @StorageLink('popupSkinId') private popupSkin: string = PopupSkins.DEFAULT_ID;
  @StorageLink('popupVisible') @Watch('onPopupVisibleChanged') private popupVisible: boolean = false;
  @StorageLink('popupPod') private popupPod: PodState = new PodState();
  @StorageLink('desktopPopupEnabled') private desktopPopupEnabled: boolean = false;
  @StorageLink('desktopEnterTick') @Watch('onDesktopEnterTick') private desktopEnterTick: number = 0;
  @State private desktopShell: boolean = false;
  private desktopSeenPopup: boolean = false;
  private desktopLeaving: boolean = false;
  private service: PodsService = PopupRuntime.pods;
  private modes: string[] = ['关闭', '降噪', '通透', '自适应'];
  private models: number[] = [0, 0x0220, 0x0f20, 0x1320, 0x1920, 0x1b20, 0x0e20, 0x1420, 0x2420, 0x2720, 0x0a20, 0x1f20, 0x2d20, 0x3620, 0x3020];

  aboutToAppear(): void {
    this.service.onChange = () => { this.view = new PodsView(this.service); };
    this.auth.onChange = () => {
      const hadUser = this.accountState.user !== undefined;
      const state = new AccountView();
      state.user = this.auth.view.user; state.busy = this.auth.view.busy;
      state.feedback = this.auth.view.feedback; state.cooldownUntil = this.auth.view.cooldownUntil;
      this.accountState = state;
      if (state.user && this.pendingTab >= 0) this.enterPendingTab();
      if (hadUser && !state.user) {
        // Logout/expired session must not leave the gated tabs reachable.
        this.accountSheetOpen = false; this.pendingTab = -1;
        if (this.section === 1 || this.section === 2) { this.section = 0; this.scroller.scrollEdge(Edge.Top); }
      }
    };
    this.loadPrivacy();
    this.timer = setInterval(() => {
      this.now = Date.now();
      if (this.noticeItems.length > 1) this.noticeIndex = Math.floor(this.now / 4000) % this.noticeItems.length;
    }, 1000);
  }
  private async loadPrivacy(): Promise<void> {
    try {
      await PrivacyConsent.initialize(this.context());
      this.privacyAccepted = PrivacyConsent.isAccepted();
      if (this.privacyAccepted) {
        this.desktopShell = this.desktopPopupEnabled;
        this.startServices();
      }
    } catch (_) { this.privacyError = '隐私设置读取失败，请点击重试'; }
    finally { this.privacyLoaded = true; }
  }
  private startServices(): void {
    if (!PrivacyConsent.isAccepted()) return;
    PopupRuntime.initialize(this.context()).catch((error: Error) => { this.toast(error.message || '卡片设置读取失败，请重试'); });
    this.service.initialize(this.context()).then(async () => { this.view = new PodsView(this.service); await this.service.resumeDiscovery(this.context()); }).catch(() => {
      this.service.message = '本地设置读取失败，请重新打开应用'; this.view = new PodsView(this.service);
    });
    this.auth.restore().catch(() => { this.toast('账号状态恢复失败，请重新登录'); });
    this.loadNotices();
  }
  private async loadNotices(): Promise<void> {
    if (!PrivacyConsent.isAccepted()) return;
    const generation = ++this.noticeGeneration;
    try {
      const items = await this.noticeApi.load();
      if (generation !== this.noticeGeneration || !this.privacyAccepted) return;
      this.noticeItems = items;
      if (this.noticeIndex >= items.length) this.noticeIndex = 0;
    } catch (_) {
      // 公告只是附加内容，网络失败时保留已有公告或安静隐藏，不影响耳机功能。
    }
  }
  private openNotice(): void {
    if (this.noticeItems.length === 0) return;
    NoticeStore.set(this.noticeItems[this.noticeIndex % this.noticeItems.length]);
    this.getUIContext().getRouter().pushUrl({ url: 'pages/NoticeDetail' })
      .catch(() => { this.toast('公告页面暂时无法打开'); });
  }
  private openPolicy(terms: boolean): void { this.getUIContext().getRouter().pushUrl({ url: 'pages/Policy', params: { terms: terms } }).catch(() => { this.toast('协议页面暂时无法打开'); }); }
  private enterSection(index: number): boolean {
    if (index !== 0 && !this.accountState.user) {
      this.pendingTab = index;
      this.accountSheetOpen = true;
      this.auth.clearFeedback();
      return false;
    }
    this.pendingTab = -1;
    this.section = index; this.scroller.scrollEdge(Edge.Top);
    if (index === 2) this.aliasInput = this.view.alias;
    return true;
  }
  private enterPendingTab(): void {
    const target = this.pendingTab;
    if (target !== 1 && target !== 2) return;
    this.pendingTab = -1;
    this.section = target; this.scroller.scrollEdge(Edge.Top);
    if (target === 2) this.aliasInput = this.view.alias;
  }
  private openAccountDeletion(): void {
    this.accountSheetOpen = false;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/AccountDeletion' })
      .catch(() => { this.toast('注销账号页面暂时无法打开'); });
  }
  private async acceptPrivacy(): Promise<void> {
    if (this.privacyBusy) return;
    this.privacyBusy = true;
    try {
      await PrivacyConsent.accept(); this.privacyAccepted = true; this.privacyError = '';
      this.desktopShell = this.desktopPopupEnabled; this.startServices();
    } catch (error) { this.privacyError = (error as Error).message; }
    finally { this.privacyBusy = false; }
  }
  private requestRevoke(): void {
    this.getUIContext().getPromptAction().showDialog({ title: '撤回隐私同意',
      message: '将停止蓝牙连接、取消账号请求并清除本机登录凭据。服务端账号不会被注销。',
      buttons: [{ text: '取消', color: '#888888' }, { text: '撤回同意', color: '#DD5555' }]
    }).then(async (result) => {
      if (result.index !== 1) return;
      this.privacyBusy = true; this.auth.cancel(); this.privacyAccepted = false;
      this.privacyError = '';
      this.noticeApi.cancel(); this.noticeGeneration++; this.noticeItems = [];
      const cleanup = PopupRuntime.revokeDisplays().catch((error: Error) => { this.privacyError += error.message; });
      try { await PrivacyConsent.revoke(); } catch (error) { this.privacyError += (error as Error).message; }
      await cleanup;
      this.desktopShell = false; this.desktopLeaving = false; this.desktopSeenPopup = false; this.restoreWindow();
      PopupRuntime.shutdown(); this.service.dispose();
      try { await this.auth.revoke(); } catch (error) { this.privacyError += (error as Error).message; }
      this.privacyBusy = false; this.accountSheetOpen = false; this.section = 0; this.view = new PodsView(this.service);
    });
  }
  aboutToDisappear(): void {
    clearInterval(this.timer);
    this.noticeGeneration++; this.noticeApi.cancel();
    this.service.onChange = () => {};
    if (!PopupRuntime.foreground && !PopupRuntime.backgroundRunning) this.service.dispose();
    this.auth.cancel();
  }
  onBackPress(): boolean {
    if (!this.privacyAccepted) return true;
    if (this.popupVisible) { PopupRuntime.dismiss(); return true; }
    if (this.accountSheetOpen) { this.accountSheetOpen = false; this.pendingTab = -1; return true; }
    return false;
  }
  onPageShow(): void {
    if (this.privacyAccepted) {
      const pendingSection = AppStorage.get<number>('pendingSection');
      if (pendingSection === 2) {
        AppStorage.setOrCreate('pendingSection', -1);
        this.accountSheetOpen = false;
        this.enterSection(2);
      }
      this.loadNotices();
    }
  }
  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  private model(): number { return this.view.selected.model; }
  private stale(): boolean {
    if (!this.view.ready && this.view.selected.source === 'paired') {
      const paired = this.view.paired.find((pod: PairedPod) => pod.id === this.view.selected.id);
      if (paired && !paired.connected) return true;
    }
    return this.view.selected.seenAt > 0 && !this.view.ready && this.now - this.view.selected.seenAt > 30000;
  }
  private canControl(): boolean { return this.view.ready && this.view.pending < 0; }
  private send(command: number, value: number): void { this.service.send(command, value); }
  private scan(): void { if (this.privacyAccepted) this.service.startScan(this.context()); }
  private toast(message: string): void { this.getUIContext().getPromptAction().showToast({ message: message }); }
  private percent(level: number): string { return level < 0 ? '—' : `${level}%`; }
  private pairedBattery(pod: PairedPod): string {
    if (pod.batteryAt <= 0) return '';
    if (pod.single) return `耳机 ${this.percent(pod.left)}`;
    return `左 ${this.percent(pod.left)} · 右 ${this.percent(pod.right)} · 盒 ${this.percent(pod.caseBattery)}`;
  }
  private batteryNote(): string {
    if (this.view.ready) {
      return this.view.selected.batteryAt > 0 ? '电量来自耳机实时回报' : '控制已连接，等待耳机电量回报';
    }
    if (this.view.selected.batteryAt > 0 && this.view.selected.source === 'paired') return '电量来自系统蓝牙，— 表示暂无数据';
    return '广播电量精度为 10%；— 表示暂无数据';
  }
  private copyDiagnostics(): void {
    const text = `Podvexa 1.3.4\n蓝牙扫描：${this.view.scanning}\n控制连接：${this.view.ready}\n型号：${modelName(this.model())}\n状态：${this.view.message}\n电量：${this.view.selected.left}/${this.view.selected.right}/${this.view.selected.caseBattery}\n阶段：${this.service.phase}\n${this.service.diagnostics.join('\n')}\n不包含蓝牙地址、序列号或密钥`;
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text))
      .then(() => { this.toast('诊断信息已复制'); }).catch(() => { this.toast('复制失败，请重试'); });
  }

  @Builder
  heading(title: string) {
    Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#A5A5AE')
      .width('100%').padding({ left: 18, top: 22, bottom: 9 })
  }
  @Builder
  line(title: string, value: string) {
    Row() {
      Text(title).fontSize(16).fontColor('#F4F4F6').layoutWeight(1)
      Text(value).fontSize(14).fontColor('#A5A5AE').maxLines(2).textAlign(TextAlign.End).constraintSize({ maxWidth: '58%' })
    }.width('100%').padding(18).constraintSize({ minHeight: 58 })
  }
  @Builder
  toggle(title: string, subtitle: string, command: number) {
    Row({ space: 12 }) {
      Column({ space: 5 }) {
        Text(title).fontSize(16).fontColor('#F4F4F6').width('100%')
        Text(this.view.settings.has(command) ? subtitle : '尚未收到此设置的当前状态').fontSize(12).fontColor('#A5A5AE').width('100%')
      }.layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.view.settings.get(command) === 1 })
        .selectedColor('#35D892').enabled(this.canControl())
        .onChange((on: boolean) => {
          if (on !== (this.view.settings.get(command) === 1)) this.send(command, on ? 1 : 2);
        })
    }.padding(18).width('100%')
  }
  @Builder
  choice(title: string, choices: string[], command: number) {
    Column({ space: 12 }) {
      Text(title).fontSize(15).fontColor('#F4F4F6').width('100%')
      Row({ space: 6 }) {
        ForEach(choices, (label: string, index: number) => {
          Button(label).layoutWeight(1).height(36).fontSize(12)
            .backgroundColor(this.view.settings.get(command) === (command === 0x1f ? (index + 1) * 20 : index) ? '#F1F1F5' : '#35353C')
            .fontColor(this.view.settings.get(command) === (command === 0x1f ? (index + 1) * 20 : index) ? '#17171C' : '#E0E0E6')
            .enabled(this.canControl() && this.model() !== 0)
            .onClick(() => { this.send(command, command === 0x1f ? (index + 1) * 20 : index); })
        })
      }.width('100%')
    }.padding(18).width('100%')
  }
  @Builder
  deviceHero() {
    Column({ space: 8 }) {
      Text(this.view.selected.id ? this.view.alias : '你的 AirPods，\n自在连接。')
        .fontSize(this.view.selected.id ? 28 : 34).fontWeight(FontWeight.Medium)
        .fontColor('#FAFAFC').textAlign(TextAlign.Center).margin({ top: 20 }).maxLines(2)
      Text(this.view.ready ? '控制通道已连接' : this.view.selected.id ? (this.view.selected.source === 'paired' ? '已选择配对设备 · 控制未连接' : this.stale() ? '上次发现的设备' : '附近广播 · 尚未连接控制') : '让熟悉的体验，来到鸿蒙。')
        .fontSize(13).fontColor(this.view.ready ? '#35D892' : '#A5A5AE')
      Row({ space: 0 }) {
        if (this.model() === 0x3620 || this.model() === 0x3020) {
          Image($r('app.media.popup_airpods_gen5_buds')).objectFit(ImageFit.Contain).width('80%').height(150)
        } else {
          Image($r('app.media.device_airpods_pro2_left')).objectFit(ImageFit.Contain).width('23%').height(150)
          Image($r('app.media.device_airpods_pro2_right')).objectFit(ImageFit.Contain).width('23%').height(150)
          Image($r('app.media.device_airpods_pro2_case')).objectFit(ImageFit.Contain).width('48%').height(150)
        }
      }.width('100%').justifyContent(FlexAlign.Center).margin({ top: 16, bottom: 12 })
        .accessibilityText('AirPods Pro 示意图')
      if (this.model() !== 0x1420 && this.model() !== 0x2420) {
        Text(this.model() === 0x3620 || this.model() === 0x3020 ? 'AirPods 第 5 代外观示意' : 'AirPods Pro 外观示意').fontSize(10).fontColor('#777780')
      }
      Row() {
        BatteryCell({ label: this.view.selected.single ? '耳机' : '左耳', level: this.view.selected.left,
          charging: this.view.selected.leftCharging, stale: this.stale() })
        if (!this.view.selected.single) {
          BatteryCell({ label: '右耳', level: this.view.selected.right, charging: this.view.selected.rightCharging, stale: this.stale() })
          BatteryCell({ label: '充电盒', level: this.view.selected.caseBattery, charging: this.view.selected.caseCharging, stale: this.stale() })
        }
      }.width('100%').margin({ top: 6 })
      if (this.view.system && this.view.system.id !== this.view.selected.id && this.view.system.batteryAt > 0) {
        Text(`系统蓝牙电量 · ${this.view.system.name}`).fontSize(11).fontColor('#7EE2B3').width('100%').textAlign(TextAlign.Center)
        if (this.view.system.single) {
          Text(`耳机 ${this.percent(this.view.system.left)}`).fontSize(12).fontColor('#E0E0E7')
        } else {
          Text(`左 ${this.percent(this.view.system.left)} · 右 ${this.percent(this.view.system.right)} · 盒 ${this.percent(this.view.system.caseBattery)}`)
            .fontSize(12).fontColor('#E0E0E7')
        }
      }
      Text(this.batteryNote())
        .fontSize(11).fontColor('#888891')
    }.width('100%')
  }
  @Builder
  connectionCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('●').fontSize(10).fontColor(this.view.ready ? '#35D892' : '#FFB454')
        Text(this.view.message).fontSize(13).fontColor('#CACAD1').layoutWeight(1).lineHeight(19)
      }.width('100%')
      Row({ space: 10 }) {
        Button(this.view.scanning ? '停止扫描' : '发现耳机').layoutWeight(1).height(42)
          .backgroundColor('#F1F1F5').fontColor('#17171C').fontSize(14)
          .onClick(() => {
            if (this.view.scanning) { PopupRuntime.stopDiscovery().catch(() => { this.toast('停止扫描失败，请重试'); }); } else this.scan();
          })
        Button(this.view.ready || this.view.connecting ? '断开连接' : '连接设备').layoutWeight(1).height(42)
          .backgroundColor('#36363C').fontColor('#FFFFFF').fontSize(14)
          .onClick(() => {
            if (this.view.ready || this.view.connecting) {
              this.service.disconnect(); this.service.message = '已断开控制连接'; this.view = new PodsView(this.service);
            } else { if (this.enterSection(1)) this.scan(); }
          })
      }
      Button('查看皮肤电量卡片').height(36).fontSize(13).backgroundColor(Color.Transparent).fontColor('#A5CDBB')
        .onClick(() => { PopupRuntime.showCurrent(); })
    }.padding(18).backgroundColor('#202024').borderRadius(22).margin({ top: 24 }).width('100%')
  }
  @Builder
  listeningModes() {
    this.heading('聆听模式')
    Row({ space: 4 }) {
      ForEach(this.modes, (mode: string, index: number) => {
        Column({ space: 8 }) {
          Text(index === 0 ? '○' : index === 1 ? '◉' : index === 2 ? '◎' : '✧').fontSize(25).fontColor(this.view.settings.get(0x0d) === index + 1 ? '#15151A' : '#DFDFE5')
          Text(mode).fontSize(12).fontColor(this.view.settings.get(0x0d) === index + 1 ? '#15151A' : '#DFDFE5')
        }.layoutWeight(1).height(76).justifyContent(FlexAlign.Center).borderRadius(18)
          .backgroundColor(this.view.settings.get(0x0d) === index + 1 ? '#F1F1F5' : Color.Transparent)
          .opacity((index === 3 && !hasAdaptive(this.model())) || !this.canControl() || !hasAnc(this.model()) ? 0.35 : 1)
          .enabled(this.canControl() && hasAnc(this.model()) && (index !== 3 || hasAdaptive(this.model())))
          .onClick(() => { this.send(0x0d, index + 1); })
          .accessibilityText(mode + (this.view.settings.get(0x0d) === index + 1 ? '，已选择' : ''))
      })
    }.padding(6).backgroundColor('#202024').borderRadius(24).width('100%')
    if (!this.view.ready) {
      Text('连接已配对耳机后可调整设置').fontSize(12).fontColor('#9696A0').padding({ top: 10, left: 16 }).width('100%')
    }
  }
  @Builder
  noticeBar() {
    if (this.noticeItems.length > 0) {
      Row({ space: 8 }) {
        Image($r('app.media.ic_notice_megaphone')).width(26).height(26).objectFit(ImageFit.Contain)
        Text('公告').fontSize(11).fontWeight(FontWeight.Medium).fontColor('#7EE2B3')
          .backgroundColor('#1E3528').borderRadius(8).padding({ left: 7, right: 7, top: 3, bottom: 3 })
        Text(this.noticeItems[this.noticeIndex % this.noticeItems.length].title).fontSize(13)
          .fontWeight(FontWeight.Medium).fontColor('#ECECF2').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text('›').fontSize(18).fontColor('#7EE2B3')
      }.width('100%').padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor('#1A2020').borderRadius(16)
        .border({ width: 0.5, color: '#2B3A33' })
        .margin({ top: 6 })
        .onClick(() => { this.openNotice(); })
        .accessibilityText('公告：' + this.noticeItems[this.noticeIndex % this.noticeItems.length].title + '，查看详情')
    }
  }
  @Builder
  devicePage() {
    this.noticeBar()
    this.deviceHero()
    this.connectionCard()
    this.listeningModes()
    this.heading('耳机设置')
    Column() {
      this.toggle('自动入耳检测', '更改耳机的佩戴检测设置', 0x0a)
      Divider().color('#35353B').margin({ left: 18, right: 18 })
      if (hasAdaptive(this.model())) {
        this.toggle('对话感知', '与人交谈时自动降低音量', 0x28)
        Divider().color('#35353B').margin({ left: 18, right: 18 })
      }
      if (hasAnc(this.model()) && !this.view.selected.single) {
        this.toggle('单耳降噪', '仅佩戴一只耳机时允许降噪', 0x1b)
      }
    }.backgroundColor('#202024').borderRadius(22).width('100%')
    this.heading('麦克风')
    Row({ space: 6 }) {
      ForEach(['自动', '右耳', '左耳'], (label: string, index: number) => {
        Button(label).layoutWeight(1).height(44).fontSize(14)
          .backgroundColor(this.view.settings.get(1) === index ? '#F1F1F5' : '#202024')
          .fontColor(this.view.settings.get(1) === index ? '#17171C' : '#D8D8DF')
          .enabled(this.canControl() && !this.view.selected.single)
          .onClick(() => { this.send(1, index); })
      })
    }.width('100%')
    this.heading('按压与提示音')
    Column() {
      this.choice('按压速度', ['默认', '较慢', '最慢'], 0x17)
      this.choice('长按时长', ['默认', '较慢', '最慢'], 0x18)
      if (hasAdaptive(this.model())) {
        this.toggle('个性化音量', '根据环境调整媒体音量', 0x26)
        this.toggle('音量滑动控制', '允许在耳机柄上滑动调节音量', 0x25)
      }
      this.choice('提示音音量', ['20%', '40%', '60%', '80%', '100%'], 0x1f)
    }.backgroundColor('#202024').borderRadius(22).width('100%')
    this.heading('当前状态')
    Column() {
      this.line('左耳佩戴', this.view.selected.wearKnown ? (this.view.selected.leftInEar ? '已入耳' : '未入耳') : '—')
      if (!this.view.selected.single) {
        this.line('右耳佩戴', this.view.selected.wearKnown ? (this.view.selected.rightInEar ? '已入耳' : '未入耳') : '—')
      }
      this.line('充电盒', this.view.selected.lid)
      this.line('数据更新', this.view.selected.seenAt === 0 ? '暂无数据' : `${Math.max(0, Math.floor((this.now - this.view.selected.seenAt) / 1000))} 秒前`)
    }.backgroundColor('#202024').borderRadius(22).width('100%')
  }
  @Builder
  devicesPage() {
    Text('连接你的耳机').fontSize(30).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').width('100%').margin({ top: 24 })
    Text('首次使用请先在系统蓝牙设置中配对。打开盒盖发现电量，佩戴耳机连接控制。')
      .fontSize(14).fontColor('#A5A5AE').lineHeight(23).margin({ top: 12 }).width('100%')
    this.connectionCard()
    this.heading('已配对设备 · 点击连接控制')
    Text(this.view.paired.some((pod: PairedPod) => pod.connected) ? '系统音频已连接；控制通道状态单独确认' : '当前未检测到系统音频连接').fontSize(12).fontColor('#A5A5AE').width('100%').padding({ left: 18, bottom: 8 })
    Column() {
      if (this.view.paired.length === 0) this.line('暂无已配对设备', '点击发现耳机刷新')
      ForEach(this.view.paired, (pod: PairedPod) => {
        Column({ space: 4 }) {
          this.line(pod.name, '连接 ›')
          if (pod.batteryAt > 0) {
            Text(this.pairedBattery(pod)).fontSize(12).fontColor('#7EE2B3').padding({ left: 18, bottom: 2 }).width('100%')
          }
          Text(pod.id).fontSize(11).fontColor('#80808A').padding({ left: 18, bottom: 14 }).width('100%')
        }.onClick(() => { this.service.connect(this.context(), pod); this.section = 0; })
      }, (pod: PairedPod) => pod.id)
    }.backgroundColor('#202024').borderRadius(22).width('100%')
    this.heading('附近广播 · 点击查看电量')
    Column() {
      if (this.view.devices.length === 0) {
        Column({ space: 10 }) {
          Text('等待 AirPods 出现').fontSize(17).fontColor('#E0E0E7')
          Text('将耳机放回盒中，打开盒盖并靠近手机。\n这里只显示可解析的 Apple 耳机广播。').fontSize(13).lineHeight(21).textAlign(TextAlign.Center).fontColor('#9999A3')
        }.padding(28).width('100%')
      }
      ForEach(this.view.devices, (pod: PodState) => {
        Column() {
          this.line(pod.name, `${pod.rssi} dBm ›`)
          Text(pod.id).fontSize(11).fontColor('#80808A').padding({ left: 18, bottom: 14 }).width('100%')
        }.onClick(() => { this.service.select(pod); this.section = 0; })
      }, (pod: PodState) => pod.id)
    }.backgroundColor('#202024').borderRadius(22).width('100%')
    Text('附近广播未验证归属；地址可能变化。请核对设备，勿仅凭型号判断。')
      .fontSize(12).fontColor('#9999A3').lineHeight(20).margin({ top: 14 }).width('100%')
  }
  @Builder
  settingsPage() {
    Text('设置与设备信息').fontSize(28).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').width('100%').margin({ top: 24 })
    this.heading('账号与隐私')
    Column() {
      this.line('我的账号', this.accountState.user ? '已登录 ›' : '登录 / 注册 ›')
    }.backgroundColor('#202024').borderRadius(22).width('100%').onClick(() => { this.accountSheetOpen = true; })
    Column() {
      Row() { this.line('隐私政策', '查看 ›') }.onClick(() => { this.openPolicy(false); })
      Row() { this.line('用户协议', '查看 ›') }.onClick(() => { this.openPolicy(true); })
      Row() { this.line('注销账号', '申请 ›') }.onClick(() => { this.openAccountDeletion(); })
      Row() { this.line('撤回隐私同意', '管理 ›') }.onClick(() => { this.requestRevoke(); })
    }.backgroundColor('#202024').borderRadius(22).margin({ top: 12 }).width('100%')
    this.heading('开盖弹窗')
    Column() {
      this.line('弹窗皮肤与后台监测', '后台皮肤列表 ›')
    }.backgroundColor('#202024').borderRadius(22).width('100%')
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/PopupSettings' }).catch(() => { this.toast('弹窗设置暂时无法打开'); });
      })
    this.heading('本机备注名')
    Column({ space: 12 }) {
      TextInput({ placeholder: '仅修改此应用内显示名称', text: this.aliasInput })
        .fontColor('#FFFFFF').placeholderColor('#888891').backgroundColor('#303036').maxLength(40)
        .onChange((value: string) => { this.aliasInput = value; })
      Button('保存备注名').width('100%').backgroundColor('#F1F1F5').fontColor('#17171C')
        .enabled(this.view.selected.id.length > 0)
        .onClick(() => { this.service.saveAlias(this.aliasInput).then(() => { this.toast('备注名已保存'); }).catch(() => { this.toast('保存失败，请重试'); }); })
    }.padding(18).backgroundColor('#202024').borderRadius(22).width('100%')
    this.heading('设备型号')
    Column({ space: 12 }) {
      Text('广播会自动识别型号；连接时会尝试读取耳机型号；若未识别，请选择实际型号，设置将保存在本机。')
        .fontSize(13).fontColor('#A5A5AE').lineHeight(21).width('100%')
      Select(this.models.map((model: number): SelectOption => { return { value: model === 0 ? '请选择型号' : modelName(model) }; }))
        .value(modelName(this.model())).fontColor('#FFFFFF').width('100%')
        .onSelect((index: number) => { this.service.setModel(this.models[index]).catch(() => { this.toast('型号暂未保存，请重试'); }); })
    }.padding(18).backgroundColor('#202024').borderRadius(22).width('100%')
    this.heading('连接诊断')
    Column() {
      this.line('协议', 'Apple Continuity / AACP')
      this.line('控制通道', this.view.ready ? '已收到耳机回报' : '尚未连接')
      this.line('设置确认', this.view.pending >= 0 ? '等待耳机回报' : '无待处理命令')
      Button('复制诊断信息').margin(16).backgroundColor('#36363C').fontColor('#FFFFFF').onClick(() => { this.copyDiagnostics(); })
    }.backgroundColor('#202024').borderRadius(22).width('100%')
    Text('若控制连接提示 L2CAP 被拒绝：部分 HarmonyOS 7 版本的蓝牙栈对固定 PSM 只协商 ERTM，而 AirPods 只接受 Basic 模式；应用侧无法绕过，需等待系统蓝牙更新。电量显示不受影响。')
      .fontSize(12).fontColor('#9696A0').lineHeight(20).width('100%').padding({ left: 18, right: 18, top: 8 })
    this.heading('关于 Podvexa')
    Column({ space: 12 }) {
      Text('为鸿蒙打造的 AirPods 伴侣').fontSize(17).fontColor('#F4F4F6').width('100%')
      Text('AirPods、AirPods Pro 等为 Apple Inc. 的商标。Podvexa 与 Apple Inc. 无关联，亦未获其认可或授权。')
        .fontSize(12).fontColor('#A5A5AE').lineHeight(20).width('100%')
      Text('界面参考 LibrePods，广播解析移植自 CAPod，控制协议参考 LibrePods。开源协议：GPL-3.0-or-later。')
        .fontSize(13).fontColor('#A5A5AE').lineHeight(22).width('100%')
      Text('开启后台监测后可在系统允许的蓝牙长时任务中扫描并发送开盖通知。手机跨应用自定义浮窗受系统限制；空间音频、助听与跨设备切换尚未实现。')
        .fontSize(13).fontColor('#A5A5AE').lineHeight(22).width('100%')
      Text('蓝牙数据保留在本机，注册登录按远程协议处理账号信息。').fontSize(12).fontColor('#35D892').width('100%')
    }.padding(18).backgroundColor('#202024').borderRadius(22).width('100%')
  }
  @Builder
  privacyPage() {
    Scroll() {
      Column({ space: 22 }) {
        Image($r('app.media.podvexa_icon')).width(80).height(80).margin({ top: 32 })
        Text('个人信息保护提示').fontSize(29).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').width('100%')
        Text('欢迎使用 Podvexa。使用前请阅读并同意《用户协议》和《隐私政策》。').fontSize(15).fontColor('#D0D0D8').lineHeight(24).width('100%')
        Column({ space: 14 }) {
          Text('蓝牙信息用于在本机发现与控制耳机；蓝牙权限会在使用相关功能时另行申请。').fontSize(14).fontColor('#D0D0D8').lineHeight(23).width('100%')
          Text('注册登录会将账号、手机号、验证码和密码等必要信息发送至 Podvexa 账号服务。登录凭据保存在鸿蒙系统安全存储中。登录后可进入设备与设置；首页电量与公告无需登录。').fontSize(14).fontColor('#D0D0D8').lineHeight(23).width('100%')
          Text('可选后台监测会申请通知并运行蓝牙长时任务，保存监测耳机和皮肤偏好到本机。同意前不初始化蓝牙、不恢复账号会话；主动查看协议时才加载远程页面。').fontSize(13).fontColor('#A5A5AE').lineHeight(22).width('100%')
          Text('除提供账号服务、短信验证与蓝牙耳机功能所必需外，不会向第三方出售或共享您的个人信息。').fontSize(13).fontColor('#A5A5AE').lineHeight(22).width('100%')
        }.padding(22).backgroundColor('#202024').borderRadius(22).width('100%')
        Row({ space: 16 }) {
          Text('《用户协议》').fontSize(15).fontColor('#7EE2B3').onClick(() => { this.openPolicy(true); })
          Text('《隐私政策》').fontSize(15).fontColor('#7EE2B3').onClick(() => { this.openPolicy(false); })
        }.width('100%')
        if (this.privacyError) {
          Text(this.privacyError).fontSize(13).fontColor('#FFCB85').width('100%')
          Button('重试读取').onClick(() => { this.privacyError = ''; this.loadPrivacy(); })
        }
        Button(this.privacyBusy ? '保存中…' : '同意并继续').id('privacy_accept').width('100%').height(48)
          .backgroundColor('#F1F1F5').fontColor('#17171C').enabled(this.privacyLoaded && !this.privacyBusy)
          .onClick(() => { this.acceptPrivacy(); })
        Button('不同意并退出').id('privacy_decline').width('100%').height(44).backgroundColor('#303036').fontColor('#D0D0D8')
          .onClick(() => { this.context().terminateSelf(); })
        Text('点击“同意并继续”即表示您已阅读并同意上述协议；不同意将退出应用，无法使用蓝牙耳机功能。')
          .fontSize(12).fontColor('#888891').lineHeight(20).width('100%')
      }.padding({ left: 24, right: 24, bottom: 30 }).width('100%').constraintSize({ maxWidth: 600 })
    }.width('100%').height('100%').backgroundColor('#101013')
  }
  @Builder
  mainContent() {
    if (!this.privacyAccepted) {
      this.privacyPage()
    } else {
    Column() {
      Row() {
        Text('Podvexa').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').layoutWeight(1)
        Text('鸿蒙版').fontSize(11).fontColor('#A5A5AE').padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .border({ width: 1, color: '#36363C' }).borderRadius(12)
      }.padding({ left: 24, right: 24, top: 12, bottom: 14 }).width('100%')
      Scroll(this.scroller) {
        Column() {
          if (this.section === 0) this.devicePage()
          else if (this.section === 1) this.devicesPage()
          else this.settingsPage()
        }.padding({ left: 20, right: 20, bottom: 32 }).width('100%').constraintSize({ maxWidth: 600 })
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      Row() {
        ForEach(['耳机', '设备', '设置'], (tab: string, index: number) => {
          Column({ space: 5 }) {
            Image(index === 0 ? $r('app.media.nav_pods') : index === 1 ? $r('app.media.nav_devices') : $r('app.media.nav_settings')).width(23).height(23).opacity(this.section === index ? 1 : 0.45)
            Text(tab).fontSize(11).fontColor(this.section === index ? '#FFFFFF' : '#777782')
          }.layoutWeight(1).padding({ top: 12, bottom: 12 })
            .onClick(() => { this.enterSection(index); })
            .accessibilityText(tab + (this.section === index ? '，当前页面' : ''))
        })
      }.width('100%').backgroundColor('#17171B').border({ width: { top: 0.5 }, color: '#303036' })
    }.width('100%').height('100%').backgroundColor('#101013')
    }
  }
  private onDesktopEnterTick(): void {
    if (!this.privacyAccepted) return;
    if (!this.desktopShell) {
      this.desktopLeaving = false;
      this.desktopShell = true;
      this.makeWindowTransparent();
    }
    if (this.popupVisible) this.desktopSeenPopup = true;
  }
  private makeWindowTransparent(): void {
    try {
      window.getLastWindow(this.context()).then((win: window.Window) => {
        win.setWindowBackgroundColor('#00000000');
        win.setWindowSystemBarProperties({
          statusBarColor: '#00000000', statusBarContentColor: '#FFFFFF',
          navigationBarColor: '#00000000', navigationBarContentColor: '#FFFFFF'
        }).catch(() => {});
      }).catch(() => {});
    } catch (_) {}
  }
  private onPopupVisibleChanged(): void {
    if (this.popupVisible) {
      if (this.desktopShell) this.desktopSeenPopup = true;
      return;
    }
    if (this.desktopShell && this.desktopSeenPopup && !this.desktopLeaving) {
      this.desktopSeenPopup = false;
      this.context().terminateSelf();
    }
  }
  private restoreWindow(): void {
    try {
      window.getLastWindow(this.context()).then((win: window.Window) => {
        win.setWindowBackgroundColor('#101013');
        win.setWindowSystemBarProperties({
          statusBarColor: '#101013', statusBarContentColor: '#FFFFFF',
          navigationBarColor: '#17171B', navigationBarContentColor: '#FFFFFF'
        }).catch(() => {});
      }).catch(() => {});
    } catch (_) {}
  }
  @Builder
  desktopWaiting() {
    Column() {
      Column({ space: 10 }) {
        Text(this.view.connecting ? '正在连接耳机…' : '等待耳机连接…')
          .fontSize(18).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
        Text('打开 AirPods 充电盒并靠近手机；连接后这里会出现电量弹窗。')
          .fontSize(13).lineHeight(20).fontColor('#D8D8DF').textAlign(TextAlign.Center)
        Button('进入 Podvexa').width('80%').height(44).fontSize(14).backgroundColor('#F1F1F5').fontColor('#17171C')
          .onClick(() => { this.desktopLeaving = true; this.desktopShell = false; this.restoreWindow(); })
        Button('返回桌面').width('80%').height(40).fontSize(13).backgroundColor('#303036').fontColor('#E5E5EB')
          .onClick(() => { this.context().terminateSelf(); })
      }.width('90%').padding(20).backgroundColor('#202024').borderRadius(20)
    }.width('100%').height('100%').padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
  }
  build() {
    Stack() {
      if (!this.desktopShell || !this.privacyAccepted) this.mainContent()
      if (this.privacyAccepted && this.popupVisible) {
        Column() {
          Blank()
          Scroll() {
            PopupCard({ skinId: this.popupSkin, pod: this.popupPod, source: this.displaySource,
              connected: this.view.ready && this.view.selected.id === this.popupPod.id,
              showActions: true,
              onClose: () => { PopupRuntime.dismiss(); },
              onSettings: () => {
                if (this.desktopShell) {
                  this.desktopLeaving = true; this.desktopShell = false; this.restoreWindow();
                }
                PopupRuntime.dismiss(); this.accountSheetOpen = false;
                this.enterSection(2);
              } })
              .onClick(() => {})
          }.width('100%').constraintSize({ maxHeight: '86%' }).scrollBar(BarState.Off)
          Blank()
        }.width('100%').height('100%').padding({ left: 24, right: 24 })
          .backgroundColor(this.desktopShell ? Color.Transparent : '#59000000')
      }
      if (this.privacyAccepted && this.desktopShell && !this.popupVisible) this.desktopWaiting()
      if (this.privacyAccepted && !this.desktopShell && this.accountSheetOpen) { this.accountSheetOverlay() }
    }.width('100%').height('100%')
  }

  @Builder
  accountSheetOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor('#99000000')
        .onClick(() => { this.accountSheetOpen = false; this.pendingTab = -1; })
      Column() {
        Row() { Rect().width(36).height(4).radius(2).fill('#C2C2CA') }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 4 })
        Scroll() {
          AccountPanel({ state: this.accountState,
            onSubmit: async (register: boolean, account: string, password: string, confirm: string, code: string, agreed: boolean): Promise<boolean> => {
              await this.auth.submit(register, account, password, confirm, code, agreed);
              const success = this.auth.view.user !== undefined;
              if (success) this.accountSheetOpen = false;
              return success;
            },
            onCode: (phone: string, agreed: boolean) => { this.auth.sendCode(phone, agreed); },
            onModeChange: () => { this.auth.clearFeedback(); },
            onLogout: () => { this.auth.logout(); }, onDelete: () => { this.openAccountDeletion(); }, onRevoke: () => { this.requestRevoke(); },
            onPolicy: (terms: boolean) => { this.openPolicy(terms); }
          })
        }.constraintSize({ maxHeight: '82%' }).width('100%').scrollBar(BarState.Off)
      }
      .width('100%').constraintSize({ maxHeight: '90%' }).backgroundColor('#FFFFFF')
      .borderRadius({ topLeft: 28, topRight: 28 }).clip(true)
    }.width('100%').height('100%')
  }

}
