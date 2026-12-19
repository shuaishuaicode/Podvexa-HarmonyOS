import { webview } from '@kit.ArkWeb';
import { PopupOverlay } from '../components/PopupOverlay';
import { PopupRuntime } from '../popup/PopupRuntime';
import { AccountConfig } from '../account/AccountConfig';
interface PolicyParams { terms?: boolean; }

@Entry
@Component
struct Policy {
  @State private terms: boolean = false;
  @State private failed: boolean = false;
  @State private loading: boolean = true;
  private controller: webview.WebviewController = new webview.WebviewController();
  aboutToAppear(): void { this.terms = (this.getUIContext().getRouter().getParams() as PolicyParams)?.terms === true; }
  private fromPopupSettings(): void {
    PopupRuntime.dismiss();
    AppStorage.setOrCreate('pendingSection', 2);
    this.getUIContext().getRouter().back();
  }
  build() {
    Stack() {
    Column({ space: 12 }) {
      Row() {
        Button('返回').fontSize(14).backgroundColor('#303036').fontColor('#FFFFFF').onClick(() => { this.getUIContext().getRouter().back(); })
        Text(this.terms ? '用户协议' : '隐私政策').layoutWeight(1).textAlign(TextAlign.Center).fontSize(20).fontColor('#FFFFFF')
        Blank().width(60)
      }.padding({ left: 20, right: 20, top: 12 }).width('100%')
      Text('由 Podvexa 运营者提供，内容以服务端最新版本为准。').fontSize(11).fontColor('#A5A5AE').padding({ left: 20, right: 20 })
      if (this.failed) {
        Column({ space: 20 }) {
          Text('协议暂时无法加载，请检查网络后重试。').fontSize(16).fontColor('#FFFFFF')
          Text(this.terms ? AccountConfig.TERMS_URL : AccountConfig.PRIVACY_URL).fontSize(12).fontColor('#A5A5AE')
          Button('重新加载').backgroundColor('#F1F1F5').fontColor('#17171C').onClick(() => { this.failed = false; this.loading = true; })
        }.layoutWeight(1).justifyContent(FlexAlign.Center).padding(24)
      } else {
        if (this.loading) { Text('正在加载协议…').fontSize(12).fontColor('#A5A5AE') }
        Web({ src: this.terms ? AccountConfig.TERMS_URL : AccountConfig.PRIVACY_URL, controller: this.controller })
          .javaScriptAccess(false).domStorageAccess(false).fileAccess(false).mixedMode(MixedMode.None)
          .onPageEnd(() => { this.loading = false; })
          .onErrorReceive((event) => { if (event?.request.isMainFrame()) { this.failed = true; this.loading = false; } })
          .onHttpErrorReceive((event) => { if (event?.request.isMainFrame() && event.response.getResponseCode() >= 400) { this.failed = true; this.loading = false; } })
          .onOverrideUrlLoading((request) => { return !request.getRequestUrl().startsWith('https://'); })
          .layoutWeight(1).width('100%')
      }
    }.width('100%').height('100%').backgroundColor('#101013')
    PopupOverlay({ onSettings: () => { this.fromPopupSettings(); } })
    }.width('100%').height('100%')
  }
}
