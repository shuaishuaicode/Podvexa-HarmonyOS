// SPDX-License-Identifier: GPL-3.0-or-later
import { PopupOverlay } from '../components/PopupOverlay';
import { PopupRuntime } from '../popup/PopupRuntime';
import { common, Want } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AuthStore } from '../account/AuthStore';
import { AuthUser } from '../account/AuthCodec';
import { ACCOUNT_DELETION_EMAIL, accountDeletionBody, accountDeletionMailUri, deletionCopyText } from '../account/AccountDeletionRequest';

const SUPPORT_EMAIL: string = ACCOUNT_DELETION_EMAIL;

@Entry
@Component
struct AccountDeletion {
  @State private user: AuthUser | undefined = undefined;
  @State private loaded: boolean = false;
  @State private error: string = '';
  aboutToAppear(): void { this.loadUser(); }
  private async loadUser(): Promise<void> {
    try {
      this.user = await AuthStore.load();
    } catch (error) {
      this.error = (error as Error).message || '无法读取当前登录账号，请稍后重试';
    } finally { this.loaded = true; }
  }
  private displayName(): string {
    const user = this.user;
    if (!user) return '';
    if (user.nickname) return user.nickname;
    const name = user.username || user.mobile;
    return name || `用户 ${user.id}`;
  }
  private maskedMobile(): string {
    const mobile = this.user?.mobile || '';
    return mobile.length === 11 ? mobile.slice(0, 3) + '****' + mobile.slice(7) : (mobile || '未提供');
  }
  private copyRequest(): void {
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, deletionCopyText(this.user)))
      .then(() => { this.toast('已复制邮箱和注销申请内容，请发送邮件'); })
      .catch(() => { this.toast('复制失败，请手动记下邮箱 ' + SUPPORT_EMAIL); });
  }
  private openMail(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = { action: 'ohos.want.action.sendData', uri: accountDeletionMailUri(this.user) };
      context.startAbility(want).catch(() => { this.copyRequest(); this.toast('未找到邮件应用，已复制邮箱和申请内容'); });
    } catch (_) { this.copyRequest(); }
  }
  private toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message: message }); } catch (_) {}
  }
  private back(): void { this.getUIContext().getRouter().back(); }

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
          .backgroundColor('#202027').borderRadius(20).onClick(() => { this.back(); }).accessibilityText('返回')
        Text('注销账号').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').layoutWeight(1)
      }.padding({ left: 16, right: 16, top: 8, bottom: 6 }).width('100%')
      Scroll() {
        Column({ space: 16 }) {
          if (!this.loaded) {
            Text('正在读取当前账号…').fontSize(14).fontColor('#A5A5AE').padding({ top: 40 })
          } else if (this.error) {
            Text(this.error).fontSize(15).fontColor('#FFCB85').lineHeight(24).width('100%')
            Button('重新读取').fontSize(14).height(44).backgroundColor('#2C2C34').fontColor('#F5F5F7')
              .onClick(() => { this.loaded = false; this.error = ''; this.loadUser(); })
          } else if (this.user) {
            Text('注销 Podvexa 账号').fontSize(26).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').width('100%')
            Column({ space: 8 }) {
              Text(this.displayName()).fontSize(18).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').width('100%')
              Text('账号 ID：' + this.user.id).fontSize(13).fontColor('#A5A5AE').width('100%')
              Text('绑定手机号：' + this.maskedMobile()).fontSize(13).fontColor('#A5A5AE').width('100%')
            }.padding(18).backgroundColor('#1B1C21').borderRadius(18).width('100%')
            Column({ space: 12 }) {
              Text('注销说明').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').width('100%')
              Text('注销后，账号资料、绑定手机号、昵称、登录会话及账号关联权益将被删除，无法恢复。再次使用需重新注册。')
                .fontSize(14).lineHeight(23).fontColor('#D0D0D8').width('100%')
              Text('提交后我们会在 10 个工作日内完成核验并处理，结果将通过你提交申请时使用的邮箱／账号绑定联系方式告知。')
                .fontSize(14).lineHeight(23).fontColor('#D0D0D8').width('100%')
              Text('退出登录只会清除本机登录状态，不等于注销账号。为避免重复申请，处理期间请勿再次登录。')
                .fontSize(13).lineHeight(21).fontColor('#A5A5AE').width('100%')
            }.padding(18).backgroundColor('#202024').borderRadius(18).width('100%')
            Text('申请方式：发送注销申请邮件到 ' + SUPPORT_EMAIL + '。邮件会自动包含当前账号信息；如系统未安装邮件应用，可复制后自行发送。')
              .fontSize(13).lineHeight(21).fontColor('#A5A5AE').width('100%')
            Button('发送注销申请邮件').width('100%').height(50).fontSize(15)
              .backgroundColor('#F1F1F5').fontColor('#17171C').onClick(() => { this.openMail(); })
            Button('复制邮箱和申请内容').width('100%').height(46).fontSize(14)
              .backgroundColor('#2A2A31').fontColor('#E5E5EB').onClick(() => { this.copyRequest(); })
            Text('也可以直接发送邮件至 ' + SUPPORT_EMAIL + '，说明账号 ID 或绑定手机号。')
              .fontSize(12).lineHeight(20).fontColor('#888891').width('100%')
          } else {
            Text('当前没有已登录的账号').fontSize(22).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').width('100%')
            Text('如需注销 Podvexa 账号，请先登录要注销的账号，再回到本页提交申请。').fontSize(14).lineHeight(23).fontColor('#D0D0D8').width('100%')
            Text('也可以发送邮件至 ' + SUPPORT_EMAIL + '，说明账号 ID 或绑定手机号申请注销。').fontSize(14).lineHeight(23).fontColor('#D0D0D8').width('100%')
            Button('复制联系邮箱').width('100%').height(46).fontSize(14)
              .backgroundColor('#2A2A31').fontColor('#E5E5EB').onClick(() => {
                pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, SUPPORT_EMAIL))
                  .then(() => { this.toast('已复制联系邮箱'); }).catch(() => { this.toast('复制失败，请手动记下 ' + SUPPORT_EMAIL); });
              })
          }
          Button('返回').width('100%').height(44).fontSize(14).backgroundColor('#2C2C34').fontColor('#F5F5F7')
            .onClick(() => { this.back(); })
        }.padding({ left: 20, right: 20, top: 12, bottom: 30 }).width('100%').constraintSize({ maxWidth: 600 })
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
    }.width('100%').height('100%').backgroundColor('#101013')
    PopupOverlay({ onSettings: () => { this.fromPopupSettings(); } })
    }.width('100%').height('100%')
  }
}
