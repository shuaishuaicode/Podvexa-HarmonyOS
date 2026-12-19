import { AccountView } from '../account/AuthService';

@Component
export struct AccountPanel {
  @Prop state: AccountView = new AccountView();
  @State private register: boolean = false;
  @State private account: string = '';
  @State private password: string = '';
  @State private confirm: string = '';
  @State private code: string = '';
  @State private agreed: boolean = false;
  @State private now: number = Date.now();
  onSubmit: (register: boolean, account: string, password: string, confirm: string, code: string, agreed: boolean) => Promise<boolean> = async () => false;
  onCode: (phone: string, agreed: boolean) => void = () => {};
  onModeChange: () => void = () => {};
  onLogout: () => void = () => {};
  onRevoke: () => void = () => {};
  onDelete: () => void = () => {};
  onPolicy: (terms: boolean) => void = () => {};
  private timer: number = -1;
  aboutToAppear(): void { this.timer = setInterval(() => { this.now = Date.now(); }, 1000); }
  aboutToDisappear(): void { clearInterval(this.timer); this.password = ''; this.confirm = ''; this.code = ''; }
  private seconds(): number { return Math.max(0, Math.ceil((this.state.cooldownUntil - this.now) / 1000)); }
  private switchMode(register: boolean): void {
    this.register = register; this.password = ''; this.confirm = ''; this.code = ''; this.agreed = false; this.onModeChange();
  }
  private displayName(): string {
    const user = this.state.user;
    if (!user) return '';
    if (user.nickname) return user.nickname;
    const name = user.username || user.mobile;
    return /^1\d{10}$/.test(name) ? name.slice(0, 3) + '****' + name.slice(7) : name || `用户 ${user.id}`;
  }
  private mobileText(): string {
    const user = this.state.user;
    if (!user || !user.mobile) return '未提供手机号';
    return user.mobile.slice(0, 3) + '****' + user.mobile.slice(7);
  }
  private heading(): string {
    if (this.state.user) return '你的 Podvexa 账号';
    return this.register ? '创建 Podvexa 账号' : '欢迎回来';
  }
  private description(): string {
    if (this.state.user) return '在这里管理你的登录状态。';
    return this.register ? '使用手机号创建你的 Podvexa 账号。登录后可进入设备与设置。' : '使用账号或手机号登录。登录后可进入设备与设置。';
  }
  private canSubmit(): boolean { return !this.state.busy && this.agreed; }

  @Builder
  modeTab(register: boolean, label: string) {
    Column({ space: 6 }) {
      Text(label).fontSize(20).fontWeight(this.register === register ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.register === register ? '#17171B' : '#777782')
      Row().width(24).height(3).borderRadius(1.5)
        .backgroundColor(this.register === register ? '#2E9D6E' : Color.Transparent)
    }.padding({ top: 4, bottom: 2 }).alignItems(HorizontalAlign.Center)
      .onClick(() => { if (!this.state.busy) this.switchMode(register); })
      .accessibilityText(label + (this.register === register ? '，当前选项' : ''))
  }

  @Builder
  feedbackBox() {
    if (this.state.feedback) {
      Text(this.state.feedback).id('auth_feedback').fontSize(13).lineHeight(20).fontColor('#8A5B00')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%')
        .backgroundColor('#FFF4D6').borderRadius(14)
    }
  }

  @Builder
  fieldLabel(label: string) {
    Text(label).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#373842').width('100%')
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Image($r('app.media.podvexa_icon')).width(32).height(32).borderRadius(10)
        Text('Podvexa 账号').fontSize(13).fontColor('#666672').fontWeight(FontWeight.Medium)
      }.width('100%').margin({ top: 4 })

      Column({ space: 8 }) {
        Text(this.heading()).fontSize(26).fontWeight(FontWeight.Bold).fontColor('#17171B').width('100%')
        Text(this.description()).fontSize(13).lineHeight(20).fontColor('#6C6C77').width('100%')
      }.width('100%')

      if (this.state.user) {
        this.feedbackBox()
        Row({ space: 12 }) {
          Text('✓').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').width(30).height(30)
            .textAlign(TextAlign.Center).backgroundColor('#2E9D6E').borderRadius(15)
          Column({ space: 3 }) {
            Text(this.displayName()).fontSize(17).fontWeight(FontWeight.Medium).fontColor('#17171B').width('100%')
            Text('已登录').fontSize(12).fontColor('#666672').width('100%')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').padding(18).backgroundColor('#F4F5F7').borderRadius(18)
        Text('手机号：' + this.mobileText()).fontSize(13).fontColor('#666672').width('100%')
        Text('账号 ID：' + (this.state.user.id)).fontSize(12).fontColor('#73737D').width('100%')
        Text('退出登录只清除本机登录状态；注销账号会申请删除服务端账号及关联资料。')
          .fontSize(12).lineHeight(20).fontColor('#73737D').width('100%')
        Row({ space: 10 }) {
          Button(this.state.busy ? '处理中…' : '退出登录').layoutWeight(1).height(48).fontSize(15)
            .backgroundColor('#F2F3F5').fontColor('#33343A').border({ width: 0.8, color: '#D7D8DE' }).borderRadius(16)
            .enabled(!this.state.busy).onClick(() => { this.onLogout(); })
          Button('注销账号').layoutWeight(1).height(48).fontSize(15)
            .backgroundColor('#FDECEE').fontColor('#B32636').border({ width: 0.8, color: '#F0C7CC' }).borderRadius(16)
            .enabled(!this.state.busy).onClick(() => { this.onDelete(); })
        }.width('100%')
      } else {
        Row({ space: 26 }) {
          this.modeTab(false, '登录')
          this.modeTab(true, '注册')
        }.width('100%').margin({ top: 2 })

        Column({ space: 6 }) {
          this.fieldLabel(this.register ? '手机号' : '账号')
          TextInput({ placeholder: this.register ? '请输入 11 位手机号' : '手机号或账号', text: this.account })
            .id('auth_account').height(52).width('100%').fontSize(15)
            .fontColor('#17171B').placeholderColor('#8A8A95').backgroundColor('#F3F4F6')
            .borderRadius(16).maxLength(this.register ? 11 : 100).enabled(!this.state.busy)
            .onChange((value: string) => { this.account = value; this.code = ''; })
        }.width('100%').alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          this.fieldLabel('密码')
          TextInput({ placeholder: this.register ? '设置密码，至少 6 位' : '请输入密码', text: this.password })
            .id('auth_password').type(InputType.Password).height(52).width('100%').fontSize(15)
            .fontColor('#17171B').placeholderColor('#8A8A95').backgroundColor('#F3F4F6')
            .showPasswordIcon(true).passwordIcon({ onIconSrc: $r('app.media.ic_eye_open'), offIconSrc: $r('app.media.ic_eye_off') })
            .borderRadius(16).maxLength(128).enabled(!this.state.busy)
            .onChange((value: string) => { this.password = value; })
        }.width('100%').alignItems(HorizontalAlign.Start)

        if (this.register) {
          Column({ space: 6 }) {
            this.fieldLabel('确认密码')
            TextInput({ placeholder: '再次输入密码', text: this.confirm })
              .id('auth_confirm').type(InputType.Password).height(52).width('100%').fontSize(15)
              .fontColor('#17171B').placeholderColor('#8A8A95').backgroundColor('#F3F4F6')
              .showPasswordIcon(true).passwordIcon({ onIconSrc: $r('app.media.ic_eye_open'), offIconSrc: $r('app.media.ic_eye_off') })
              .borderRadius(16).maxLength(128).enabled(!this.state.busy)
              .onChange((value: string) => { this.confirm = value; })
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            this.fieldLabel('短信验证码')
            Row({ space: 8 }) {
              TextInput({ placeholder: '输入验证码', text: this.code })
                .id('auth_code').type(InputType.Number).height(52).layoutWeight(1).fontSize(15)
                .fontColor('#17171B').placeholderColor('#8A8A95').backgroundColor('#F3F4F6')
                .borderRadius(16).maxLength(10).enabled(!this.state.busy)
                .onChange((value: string) => { this.code = value; })
              Button(this.seconds() > 0 ? `${this.seconds()} 秒` : '获取验证码').height(52).width(108).fontSize(13)
                .backgroundColor('#E7F4ED').fontColor(this.seconds() > 0 ? '#7B9384' : '#1B7E57').borderRadius(16)
                .enabled(!this.state.busy && this.seconds() === 0)
                .onClick(() => { this.onCode(this.account, this.agreed); })
            }.width('100%').alignItems(VerticalAlign.Center)
            Text('注册时会处理手机号、密码及验证码；发送验证码不会读取手机短信。')
              .fontSize(11).lineHeight(18).fontColor('#6C6C77').width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }

        this.feedbackBox()

        Row({ space: 4 }) {
          Checkbox({ name: 'agreement' }).select(this.agreed).selectedColor('#2E9D6E').enabled(!this.state.busy)
            .onChange((value: boolean) => { this.agreed = value; })
          Text('我已阅读并同意').fontSize(12).fontColor('#666672')
        }.width('100%')
        Row({ space: 10 }) {
          Text('《用户协议》').fontSize(13).fontColor('#1B7E57').onClick(() => { this.onPolicy(true); })
          Text('《隐私政策》').fontSize(13).fontColor('#1B7E57').onClick(() => { this.onPolicy(false); })
        }.width('100%').padding({ left: 8 })

        Button(this.state.busy ? '处理中…' : this.register ? '注册并登录' : '登录')
          .id('auth_submit').width('100%').height(52).fontSize(16).fontWeight(FontWeight.Medium).borderRadius(16)
          .backgroundColor(this.canSubmit() ? '#2E9D6E' : '#E4EAE7')
          .fontColor(this.canSubmit() ? '#FFFFFF' : '#92A198')
          .enabled(this.canSubmit())
          .onClick(async () => {
            const success = await this.onSubmit(this.register, this.account, this.password, this.confirm, this.code, this.agreed);
            if (success) { this.password = ''; this.confirm = ''; this.code = ''; this.agreed = false; }
          })
        Text('账号信息通过 HTTPS 发送至现有账号服务，密码不会保存在本机。验证码将发送至填写的手机。')
          .fontSize(11).lineHeight(18).fontColor('#6C6C77').width('100%')
      }
      Text('撤回隐私同意').fontSize(12).fontColor('#7D7D87').padding({ top: 2 })
        .onClick(() => { this.onRevoke(); })
    }.width('100%').padding({ left: 24, right: 24, top: 4, bottom: 28 })
  }
}
