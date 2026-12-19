import { PopupSkins, PopupSkin } from '../popup/PopupSkins';
import { PopupRuntime } from '../popup/PopupRuntime';
import { PopupCard, PopupHero } from '../popup/PopupCard';
import { PodState } from '../model/Pods';
import { PopupCatalogApi, PopupProduct } from '../popup/PopupCatalogApi';
import { PrivacyConsent } from '../account/PrivacyConsent';
import { DisplayStore, WidgetData } from '../display/DisplayStore';
import { AddFormMenuItem } from '@kit.ArkUI';
import { formBindingData } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { PodArtwork } from '../popup/PodArtwork';
import { PopupOverlay } from '../components/PopupOverlay';

@Component
struct WidgetPreviewCard {
  @Prop skinId: string = PopupSkins.DEFAULT_ID;
  @Prop name: string = '我的 AirPods';
  @Prop left: string = '—';
  @Prop right: string = '—';
  @Prop caseBattery: string = '—';
  @Prop single: boolean = false;
  @Prop model: number = 0;
  @Prop syncText: string = '';
  private skin(): PopupSkin { return PopupSkins.resolve(this.skinId); }
  @Builder
  battery(label: string, value: string) {
    Column({ space: 4 }) {
      Text(label).fontSize(11).fontColor(this.skin().secondary)
      Text(value).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).maxLines(1).minFontSize(12).maxFontSize(19)
    }.layoutWeight(1)
  }
  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.skin().background) {
        Image(this.skin().background).width('100%').height('100%').objectFit(ImageFit.Cover).opacity(0.18)
      }
      Image(this.skin().decoration).width('100%').height('100%').objectFit(ImageFit.Fill).opacity(0.55)
      Column({ space: 6 }) {
        Row({ space: 5 }) {
          Image($r('app.media.popup_sprout')).width(18).height(18).fillColor(this.skin().accent)
          Text('Podvexa').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.skin().secondary).layoutWeight(1)
          Image(PodArtwork.device(this.model)).width(22).height(22).objectFit(ImageFit.Contain).fillColor(this.skin().accent)
          Text('›').fontSize(18).fontColor(this.skin().secondary)
        }.width('100%')
        Text(this.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).width('100%')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 4 }) {
          this.battery(this.single ? '耳机' : '左耳', this.left)
          if (!this.single) { this.battery('右耳', this.right); this.battery('充电盒', this.caseBattery) }
        }.width('100%').layoutWeight(1)
        Text(this.syncText).fontSize(10).fontColor(this.skin().secondary).width('100%').maxLines(1)
      }.width('100%').height('100%').padding(14)
    }.width(220).height(180).backgroundColor(this.skin().surface).borderRadius(22).clip(true)
  }
}

@Entry
@Component
struct PopupSettings {
  @StorageLink('popupSkinId') private savedSkin: string = PopupSkins.DEFAULT_ID;
  @StorageLink('popupStatus') private status: string = '';
  @StorageLink('popupTargetName') private target: string = '尚未选择';
  @StorageLink('popupBackground') private backgroundEnabled: boolean = false;
  @StorageLink('desktopPopupEnabled') private desktopPopupEnabled: boolean = false;
  @StorageLink('popupStayOpen') private popupStayOpen: boolean = false;
  @State private previewSkin: string = PopupSkins.DEFAULT_ID;
  @State private previewOpen: boolean = false;
  @State private busy: boolean = false;
  @State private feedback: string = '';
  @State private products: PopupProduct[] = [new PopupProduct()];
  @State private catalogStatus: string = '';
  @State private widgetData: WidgetData = new WidgetData();
  @State private widgetMessage: string = '';
  private readonly widgetCompId: string = 'podvexa_widget_preview';
  private catalog: PopupCatalogApi = new PopupCatalogApi();
  private catalogGeneration: number = 0;
  private sample: PodState = new PodState();
  aboutToAppear(): void {
    if (!PrivacyConsent.isAccepted()) { this.getUIContext().getRouter().back(); return; }
    this.previewSkin = this.savedSkin;
    this.refreshCatalog();
    this.sample.name = 'AirPods Pro'; this.sample.model = 0x2420;
    this.sample.left = 80; this.sample.right = 90; this.sample.caseBattery = 60; this.sample.caseCharging = true;
    this.refreshWidgetData();
  }
  aboutToDisappear(): void { this.catalogGeneration++; this.catalog.cancel(); }
  private setDesktopPopup(enabled: boolean): void {
    PopupRuntime.setDesktopPopupEnabled(enabled).then(() => {
      this.toast(enabled ? '桌面弹窗模式已开启' : '桌面弹窗模式已关闭');
    }).catch((error: Error) => { this.toast(error.message || '桌面弹窗模式设置失败'); });
  }
  private setPopupStayOpen(enabled: boolean): void {
    PopupRuntime.setPopupStayOpen(enabled).then(() => {
      this.toast(enabled ? '连接弹窗将常驻展示，手动关闭才收起' : '连接弹窗恢复 3 秒自动收起');
    }).catch((error: Error) => { this.toast(error.message || '常驻展示设置失败'); });
  }
  private async refreshCatalog(): Promise<void> {
    const generation = ++this.catalogGeneration;
    this.catalogStatus = '正在加载后台皮肤列表…';
    try {
      const products = await this.catalog.load();
      if (generation !== this.catalogGeneration) return;
      this.products = products;
      this.catalogStatus = '名称、价格和展示状态已与后台同步';
      if (!this.catalog.canApply(products.find((p: PopupProduct) => p.skin_key === this.savedSkin))) {
        await PopupRuntime.setSkin(PopupSkins.DEFAULT_ID); this.previewSkin = PopupSkins.DEFAULT_ID;
      }
    } catch (_) {
      if (generation !== this.catalogGeneration) return;
      this.products = [new PopupProduct()]; this.previewSkin = PopupSkins.DEFAULT_ID;
      this.catalogStatus = '列表加载失败，暂时仅提供经典皮肤，请刷新重试';
    }
  }
  private refreshWidgetData(): void {
    try {
      this.widgetData = DisplayStore.data(DisplayStore.read(this.getUIContext().getHostContext() as common.UIAbilityContext));
    } catch (_) {
      this.widgetData = new WidgetData();
    }
  }
  private readonly addWidgetService = (error: BusinessError): void => {
    if (error && error.code === 0) {
      this.widgetMessage = '已添加到桌面';
      this.toast('已添加到桌面');
    } else {
      this.widgetMessage = '添加失败，可长按桌面 Podvexa 图标手动添加服务卡片';
    }
  };
  private selectedProduct(): PopupProduct | undefined { return this.products.find((p: PopupProduct) => p.skin_key === this.previewSkin); }
  private toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message: message }); } catch (_) {}
  }
  private skinOf(product: PopupProduct): PopupSkin { return PopupSkins.resolve(product.skin_key); }
  private productName(product: PopupProduct): string { return product.name || PopupSkins.resolve(product.skin_key).name; }
  private isLimited(product: PopupProduct): boolean {
    return product.access_state === 'limited_free' && this.catalog.canApply(product);
  }
  private badgeText(product: PopupProduct): string {
    if (product.access_state === 'paid' || !this.catalog.canApply(product)) return '¥' + (product.price_cents / 100).toFixed(2);
    return this.isLimited(product) ? '限时免费' : '免费';
  }
  private badgeBackground(product: PopupProduct): string {
    return this.isLimited(product) ? '#B71C1C' : '#292E34';
  }
  private badgeColor(product: PopupProduct): string {
    return this.isLimited(product) ? '#FFFFFF' : '#C5CCD5';
  }
  private actionLabel(product: PopupProduct): string {
    if (this.savedSkin === product.skin_key) return '使用中';
    if (!this.catalog.canApply(product)) return '暂不可用';
    return this.isLimited(product) ? '限时试用' : '使用';
  }
  private previewActionLabel(): string {
    if (this.savedSkin === this.previewSkin) return '使用中';
    const product = this.selectedProduct();
    if (!this.catalog.canApply(product)) return '暂不可用';
    return product && this.isLimited(product) ? '限时试用' : '使用此皮肤';
  }
  private openPreview(product: PopupProduct): void {
    this.previewSkin = product.skin_key;
    this.previewOpen = true;
    this.feedback = '';
  }
  private async applySkin(skinId: string): Promise<void> {
    if (this.busy) return;
    const product = this.products.find((p: PopupProduct) => p.skin_key === skinId);
    if (!this.catalog.canApply(product)) { this.feedback = '该皮肤暂不可应用，购买功能尚未开放'; return; }
    this.busy = true; this.feedback = '';
    try {
      await PopupRuntime.setSkin(skinId);
      this.previewSkin = skinId; this.previewOpen = false;
      this.feedback = '皮肤已应用';
    } catch (error) {
      this.feedback = (error as Error).message;
      this.toast(this.feedback);
    }
    finally { this.busy = false; }
  }
  private async run(action: number): Promise<void> {
    if (this.busy) return; this.busy = true; this.feedback = '';
    try {
      if (action === 1) await PopupRuntime.useSelected();
      else if (action === 2) await PopupRuntime.startBackground();
      else if (action === 3) await PopupRuntime.stopBackground();
      else if (action === 4) await PopupRuntime.enablePartner();
      else if (action === 5) await PopupRuntime.disablePartner();
      else PopupRuntime.showCurrent();
    } catch (error) {
      this.feedback = (error as Error).message;
      this.toast(this.feedback);
    }
    finally { this.busy = false; }
  }

  @Builder
  sectionTitle(title: string, description: string) {
    Column({ space: 4 }) {
      Text(title).fontSize(18).fontWeight(FontWeight.Bold).fontColor('#F4F4F6').width('100%')
      if (description) {
        Text(description).fontSize(12).lineHeight(19).fontColor('#8E8E99').width('100%')
      }
    }.width('100%')
  }

  @Builder
  skinCard(product: PopupProduct) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        PopupHero({ skinId: product.skin_key, model: this.sample.model }).width('100%')
        Text(this.badgeText(product)).fontSize(10).fontColor(this.badgeColor(product)).fontWeight(FontWeight.Medium)
          .backgroundColor(this.badgeBackground(product)).padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(8).margin(8)
      }
      .width('100%').backgroundColor(this.skinOf(product).surface)
      .borderRadius({ topLeft: 16, topRight: 16 }).clip(true)
      .onClick(() => { this.openPreview(product); })

      Column({ space: 8 }) {
        Text(this.productName(product)).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#F1F1F5')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          .onClick(() => { this.openPreview(product); })
        Button(this.actionLabel(product)).width('100%').height(34).fontSize(12).fontWeight(FontWeight.Medium)
          .backgroundColor(this.savedSkin === product.skin_key ? '#1D2E25' : '#23232A')
          .fontColor(this.savedSkin === product.skin_key ? '#67D894' : (this.catalog.canApply(product) ? '#E5E5EB' : '#777782'))
          .border({ width: 0.8, color: '#3A3A44' })
          .enabled(!this.busy && this.savedSkin !== product.skin_key && this.catalog.canApply(product))
          .onClick(() => { this.applySkin(product.skin_key); })
      }.padding({ left: 12, right: 12, top: 10, bottom: 10 }).width('100%')
    }
    .width('48.3%').margin({ bottom: 14 })
    .backgroundColor('#1A1A1F').borderRadius(18)
    .border({ width: this.savedSkin === product.skin_key ? 1.5 : 0.5,
      color: this.savedSkin === product.skin_key ? '#67D894' : '#2F2F36' })
    .clip(true)
  }

  @Builder
  previewOverlay() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor('#D9000000')
        .onClick(() => { this.previewOpen = false; })
      Column({ space: 16 }) {
        PopupCard({ skinId: this.previewSkin, pod: this.sample, preview: true,
          onClose: () => { this.previewOpen = false; } })
        Row({ space: 12 }) {
          Button('关闭').layoutWeight(1).height(46).fontSize(15)
            .backgroundColor('#26262D').fontColor('#E8E8ED')
            .onClick(() => { this.previewOpen = false; })
          Button(this.previewActionLabel()).layoutWeight(1).height(46).fontSize(15)
            .backgroundColor('#F1F1F5').fontColor('#17171C')
            .enabled(!this.busy && this.savedSkin !== this.previewSkin && this.catalog.canApply(this.selectedProduct()))
            .onClick(() => { this.applySkin(this.previewSkin); })
        }.width('100%').constraintSize({ maxWidth: 400 })
      }.width('100%').constraintSize({ maxWidth: 480 }).padding({ left: 24, right: 24 })
    }.width('100%').height('100%')
  }

  @Builder
  addWidgetMenu() {
    Menu() {
      AddFormMenuItem({
        bundleName: 'com.hz.fuyu.pod.vexa',
        abilityName: 'PodsFormAbility',
        parameters: {
          'ohos.extra.param.key.form_dimension': 2,
          'ohos.extra.param.key.form_name': 'PodsBatteryCard',
          'ohos.extra.param.key.module_name': 'entry'
        }
      }, this.widgetCompId, {
        formBindingData: formBindingData.createFormBindingData({}),
        callback: (error: BusinessError): void => { this.addWidgetService(error); },
        style: { options: { content: '添加到桌面' } }
      });
    }
  }

  private fromPopupSettings(): void {
    PopupRuntime.dismiss();
    AppStorage.setOrCreate('pendingSection', 2);
    this.getUIContext().getRouter().back();
  }
  build() {
    Stack() {
      Column() {
        Row({ space: 8 }) {
          Button('‹').width(40).height(40).fontSize(28).padding(0).fontColor('#FFFFFF')
            .backgroundColor('#202027').borderRadius(20)
            .onClick(() => { this.getUIContext().getRouter().back(); })
            .accessibilityText('返回')
          Text('电量卡片与提醒').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').layoutWeight(1)
        }.padding({ left: 16, right: 16, top: 8, bottom: 6 }).width('100%')
        Scroll() {
          Column({ space: 18 }) {
            Row() {
              Column({ space: 4 }) {
                Text('弹窗皮肤').fontSize(22).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').width('100%')
                Text('点击卡片全屏预览；点按卡片下方的按钮应用皮肤。连接后自动弹出；默认 3 秒后自动收起，可在下方开启“连接弹窗常驻展示”。').fontSize(12).fontColor('#8E8E99').width('100%')
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Text('刷新').fontSize(13).fontColor('#7EE2B3').padding({ left: 10, top: 12, bottom: 12 })
                .onClick(() => { this.refreshCatalog(); })
            }.width('100%')

            if (this.catalogStatus) {
              Text(this.catalogStatus).fontSize(11).lineHeight(17).fontColor('#777782').width('100%')
            }
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
              ForEach(this.products, (product: PopupProduct) => {
                this.skinCard(product)
              }, (product: PopupProduct) => product.skin_key)
            }.width('100%')
            if (this.feedback) {
              Text(this.feedback).fontSize(13).fontColor('#FFCB85').padding(12).width('100%')
                .backgroundColor('#2B2418').borderRadius(12)
            }

            this.sectionTitle('监测耳机', '先在“设备”页选择附近广播，再使用下方按钮保存监测对象。随机蓝牙地址改变后需重新选择；不会按型号猜测设备归属。')
            Column({ space: 12 }) {
              Row({ space: 8 }) {
                Text('当前监测').fontSize(13).fontColor('#A5A5AE')
                Text(this.target).fontSize(14).fontColor('#F1F1F5').layoutWeight(1)
              }.width('100%')
              Button('使用当前选中的耳机广播').width('100%').height(44).fontSize(14)
                .backgroundColor('#2C2C34').fontColor('#F5F5F7').enabled(!this.busy)
                .onClick(() => { this.run(1); })
              if (this.status) {
                Text(this.status).fontSize(12).lineHeight(20).fontColor('#7EE2B3').width('100%')
              }
              Button(this.backgroundEnabled ? '停止后台监测' : '开启后台监测').width('100%').height(44).fontSize(14)
                .backgroundColor('#2C2C34').fontColor('#F5F5F7').enabled(!this.busy)
                .onClick(() => { this.run(this.backgroundEnabled ? 3 : 2); })
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            this.sectionTitle('桌面服务卡片', '小组件跟随当前皮肤，支持 2×2 和 2×4。系统版本决定自动更新周期；点击桌面卡片可打开应用并重新读取电量。')
            Column({ space: 12 }) {
              Row() {
                WidgetPreviewCard({ skinId: this.savedSkin, name: this.widgetData.name,
                  left: this.widgetData.left, right: this.widgetData.right, caseBattery: this.widgetData.caseBattery,
                  single: this.widgetData.single, model: this.widgetData.model, syncText: this.widgetData.syncText })
                  .id(this.widgetCompId)
              }.width('100%').justifyContent(FlexAlign.Center)
              Row({ space: 10 }) {
                Button('添加到桌面').layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
                  .backgroundColor('#67D894').fontColor('#102217')
                  .bindMenu(this.addWidgetMenu)
                Button('查看当前电量卡片').layoutWeight(1).height(44).fontSize(14)
                  .backgroundColor('#2C2C34').fontColor('#F5F5F7')
                  .onClick(() => { PopupRuntime.showCurrent(); this.getUIContext().getRouter().back(); })
              }.width('100%')
              if (this.widgetMessage) {
                Text(this.widgetMessage).fontSize(12).lineHeight(19).fontColor('#7EE2B3').width('100%')
              }
              Text('卡片展示最近记录和同步时间。应用未收到新数据时，保留上次电量；桌面卡片本身不持续扫描蓝牙。也可长按桌面 Podvexa 图标，选择“服务卡片”手动添加。')
                .fontSize(12).lineHeight(20).fontColor('#A5A5AE').width('100%')
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            this.sectionTitle('系统设备发现提醒', '连接已配对耳机后可开启。系统支持时，耳机经典蓝牙重连可触发发现通知，点击后查看卡片。耳机需已回报音量控制能力；首次注册可能需要系统授权。')
            Column({ space: 10 }) {
              Button('开启重连发现提醒').width('100%').height(44).fontSize(14)
                .backgroundColor('#2C2C34').fontColor('#F5F5F7').enabled(!this.busy)
                .onClick(() => { this.run(4); })
              Button('关闭设备发现提醒').width('100%').height(44).fontSize(14)
                .backgroundColor('#1E1E24').fontColor('#C9C9D1').enabled(!this.busy)
                .border({ width: 0.8, color: '#34343C' })
                .onClick(() => { this.run(5); })
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            this.sectionTitle('华为智慧生活自动弹窗', '若希望系统蓝牙连接耳机时自动唤起 Podvexa 弹窗，可在“智慧生活”App 内创建自动化场景；系统不允许普通应用代替“智慧生活”创建该场景。')
            Column({ space: 8 }) {
              Text('1. 打开“智慧生活”→ 场景 → 创建场景').fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
              Text('2. 添加条件：蓝牙设备 → 选择你的 AirPods → 已连接').fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
              Text('3. 添加动作：打开应用 → Podvexa').fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
              Text('4. 保存并启用。连接耳机时智慧生活启动 App；App 需已同意隐私政策并授予蓝牙权限，打开后会自动连接并弹出电量卡片。')
                .fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            Column({ space: 8 }) {
              Text('桌面弹窗模式').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#F1F1F5').width('100%')
              Text('开启后，经“智慧生活”打开 Podvexa 时，以透明桌面背景仅显示电量弹窗；点“关闭”或“设置”后返回桌面。').fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
              Button(this.desktopPopupEnabled ? '关闭桌面弹窗模式' : '开启桌面弹窗模式').width('100%').height(44).fontSize(14)
                .backgroundColor(this.desktopPopupEnabled ? '#2C2C34' : '#243429')
                .fontColor(this.desktopPopupEnabled ? '#F5F5F7' : '#7EE2B3')
                .onClick(() => { this.setDesktopPopup(!this.desktopPopupEnabled); })
              Text('开启后，从桌面图标正常打开应用也会先进入桌面弹窗；界面中可点“进入 Podvexa”回到完整页面。').fontSize(11).lineHeight(18).fontColor('#777782').width('100%')
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            Column({ space: 8 }) {
              Text('连接弹窗常驻展示').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#F1F1F5').width('100%')
              Text('开启后，连接耳机弹出的电量卡片不会自动收起，直到点「关闭」或「设置」。关闭后恢复 3 秒自动收起。').fontSize(12).lineHeight(19).fontColor('#A5A5AE').width('100%')
              Button(this.popupStayOpen ? '关闭常驻展示（恢复 3 秒自动收起）' : '开启常驻展示（手动关闭才收起）').width('100%').height(44).fontSize(14)
                .backgroundColor(this.popupStayOpen ? '#2C2C34' : '#243429')
                .fontColor(this.popupStayOpen ? '#F5F5F7' : '#7EE2B3')
                .onClick(() => { this.setPopupStayOpen(!this.popupStayOpen); })
            }.padding(16).backgroundColor('#1A1A1F').borderRadius(20).width('100%')

            Text('应用内：开盖显示皮肤卡片，合盖或广播超过 4 秒未更新后自动收起；主动打开的电量卡片保留至手动关闭。\n后台监测：需连接耳机并允许通知。收到开盖广播后发送电量通知，点击查看卡片；横幅、锁屏展示由系统设置决定。\n系统发现提醒：基于公开 PartnerAgent 能力，仅注册已配对身份的经典蓝牙重连，不把随机 BLE 地址当作配对地址，因此不保证仅开盖就能唤醒。\n划掉、强行停止或系统终止后的可用性受系统限制；不支持后台静默拉起自定义界面。')
              .fontSize(11).fontColor('#777782').lineHeight(20).width('100%').padding({ top: 4 })
          }.padding({ left: 16, right: 16, bottom: 32 }).width('100%').constraintSize({ maxWidth: 560 })
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      }.width('100%').height('100%').backgroundColor('#101013')
      if (this.previewOpen) { this.previewOverlay() }
      PopupOverlay({ onSettings: () => { this.fromPopupSettings(); } })
    }.width('100%').height('100%')
  }
}
