// SPDX-License-Identifier: GPL-3.0-or-later
import { PopupOverlay } from '../components/PopupOverlay';
import { PopupRuntime } from '../popup/PopupRuntime';
import { webview } from '@kit.ArkWeb';
import { AppNotice, NoticeStore } from '../notice/NoticeApi';
import { hilog } from '@kit.PerformanceAnalysisKit';

function escapeHtml(value: string): string {
  return value.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}
function pad2(value: number): string { return value < 10 ? '0' + value : '' + value; }

@Entry
@Component
struct NoticeDetail {
  @State private notice: AppNotice = new AppNotice();
  @State private missing: boolean = false;
  @State private loading: boolean = true;
  private contentRequested: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  aboutToAppear(): void {
    const item = NoticeStore.get();
    if (item && item.id && item.title && item.content && item.content.length <= 200000) {
      this.notice = item; this.missing = false;
    } else {
      this.missing = true;
    }
  }
  private dateText(): string {
    if (!this.notice.updatedAt) return '';
    const date = new Date(this.notice.updatedAt * 1000);
    return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
  }
  private html(): string {
    const title = escapeHtml(this.notice.title);
    const date = escapeHtml(this.dateText());
    return '<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width,initial-scale=1">' +
      '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; img-src https: data:; ' +
      'style-src \'unsafe-inline\'; base-uri \'none\'; form-action \'none\'; frame-src \'none\'">' +
      '<style>html,body{margin:0;background:#101013;color:#F4F4F6;-webkit-text-size-adjust:100%}' +
      'body{padding:16px 20px 44px;font-family:sans-serif}h1{font-size:22px;line-height:1.4;margin:0 0 6px}' +
      'time{display:block;color:#8E8E98;font-size:12px;margin-bottom:22px}' +
      '.article{font-size:15px;line-height:1.85;white-space:pre-wrap;overflow-wrap:anywhere}' +
      '.article a{color:#7EE2B3}.article img,.article video,.article table{max-width:100%;height:auto}' +
      '.article img{border-radius:10px}.article blockquote{border-left:2px solid #35D892;margin:12px 0;' +
      'padding:4px 12px;color:#B9C9C0}code{background:#1D2226;border-radius:5px;padding:1px 4px}</style></head>' +
      '<body><h1>' + title + '</h1>' + (date ? '<time>更新于 ' + date + '</time>' : '') +
      '<div class="article">' + this.notice.content + '</div></body></html>';
  }
  private loadContent(): void {
    this.contentRequested = true;
    this.loading = true;
    try {
      // Passing a real baseUrl makes ArkWeb parse '#' (from the embedded CSS) as a URL
      // fragment and leaves a blank page. The documented placeholder " " arguments
      // avoid that while still loading the HTML as document data.
      this.controller.loadData(this.html(), 'text/html', 'UTF-8', ' ', ' ');
    } catch (error) {
      this.loading = false;
      this.contentRequested = false;
      hilog.error(0x0000, 'NoticeDetail', 'loadData failed: %{public}s', JSON.stringify(error));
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
        Text('公告详情').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').layoutWeight(1)
        Blank().width(40)
      }.padding({ left: 16, right: 16, top: 8, bottom: 6 }).width('100%')
      if (this.missing) {
        Column({ space: 14 }) {
          Text('公告不存在或已失效').fontSize(16).fontColor('#E8E8ED')
          Button('返回').fontSize(14).height(42).backgroundColor('#2C2C34').fontColor('#F5F5F7')
            .onClick(() => { this.getUIContext().getRouter().back(); })
        }.layoutWeight(1).justifyContent(FlexAlign.Center).width('100%')
      } else {
        if (this.loading) { Text('正在加载公告…').fontSize(12).fontColor('#8E8E98').padding({ left: 20, top: 4 }) }
        Web({ src: 'about:blank', controller: this.controller })
          .javaScriptAccess(false).domStorageAccess(false).fileAccess(false).mixedMode(MixedMode.None)
          .onPageEnd(() => {
            this.loading = false;
            // Some ArkWeb builds skip onControllerAttached for about:blank. Fall back to loading
            // the generated HTML once the initial page has ended.
            if (!this.contentRequested) this.loadContent();
          })
          .onErrorReceive((event) => { if (event) this.loading = false; })
          .onOverrideUrlLoading((request) => { return !request.getRequestUrl().startsWith('https://'); })
          .layoutWeight(1).width('100%')
      }
    }.width('100%').height('100%').backgroundColor('#101013')
    PopupOverlay({ onSettings: () => { this.fromPopupSettings(); } })
    }.width('100%').height('100%')
  }
}
