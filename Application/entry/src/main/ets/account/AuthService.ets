// SPDX-License-Identifier: GPL-3.0-or-later
import { AuthApi, AuthField } from './AuthApi';
import { AuthCodec, AuthUser, AuthFailure } from './AuthCodec';
import { AuthStore } from './AuthStore';
import { PrivacyConsent } from './PrivacyConsent';

export class AccountView {
  user?: AuthUser;
  busy: boolean = false;
  feedback: string = '';
  cooldownUntil: number = 0;
}
export class AuthService {
  onChange: () => void = () => {};
  view: AccountView = new AccountView();
  private api: AuthApi = new AuthApi();
  private generation: number = 0;
  clearFeedback(): void { this.view.feedback = ''; this.publish(); }
  private publish(): void { this.onChange(); }
  private error(error: Error): void { this.view.feedback = error.message || '操作失败，请重试'; }
  async restore(): Promise<void> {
    if (!PrivacyConsent.isAccepted() || this.view.busy) return;
    this.view.busy = true; const token = this.generation; this.publish();
    try {
      const saved = await AuthStore.load();
      if (token !== this.generation || !saved) return;
      this.view.user = saved; this.publish();
      const envelope = await this.api.request('users/index', AuthApi.appFields(), saved.token);
      const user = AuthCodec.user(envelope.data);
      if (token !== this.generation) return;
      await AuthStore.save(user);
      if (token !== this.generation) { await AuthStore.clear(); return; }
      this.view.user = user; this.view.feedback = '';
    } catch (error) {
      if (token !== this.generation) return;
      if (error instanceof AuthFailure && (error.code === 401 || error.code === 403)) { this.view.user = undefined;
        try { await AuthStore.clear(); } catch (_) { this.view.feedback = '登录已失效，但本机凭据清理失败，请重试'; } }
      this.error(error as Error);
    } finally { if (token === this.generation) { this.view.busy = false; this.publish(); } }
  }
  async submit(register: boolean, account: string, password: string, confirm: string, code: string, agreed: boolean): Promise<void> {
    if (this.view.busy) return;
    const validation = AuthCodec.validate(register, account, password, confirm, code, agreed);
    if (validation) { this.view.feedback = validation; this.publish(); return; }
    this.view.busy = true; this.view.feedback = ''; const token = this.generation; this.publish();
    try {
      const fields = AuthApi.loginFields();
      fields.push(new AuthField(register ? 'username' : 'account', account.trim()), new AuthField('password', password));
      if (register) fields.push(new AuthField('mobile', account.trim()), new AuthField('code', code));
      const result = await this.api.request(register ? 'users/register' : 'users/login', fields);
      const user = AuthCodec.user(result.data);
      if (token !== this.generation) return;
      await AuthStore.save(user);
      if (token !== this.generation) { await AuthStore.clear(); return; }
      this.view.user = user; this.view.feedback = register ? '注册成功，已登录' : '登录成功';
    } catch (error) { if (token === this.generation) this.error(error as Error); }
    finally { if (token === this.generation) { this.view.busy = false; this.publish(); } }
  }
  async sendCode(phone: string, agreed: boolean): Promise<void> {
    if (this.view.busy || this.view.cooldownUntil > Date.now()) return;
    if (!agreed || !/^1[3-9]\d{9}$/.test(phone.trim())) {
      this.view.feedback = !agreed ? '请先阅读并同意用户协议和隐私政策' : '请输入有效的中国大陆手机号'; this.publish(); return;
    }
    this.view.busy = true; this.view.feedback = ''; const token = this.generation; this.publish();
    try {
      await this.api.request('sms/send', [new AuthField('mobile', phone.trim()), new AuthField('event', 'register')]);
      if (token !== this.generation) return;
      this.view.cooldownUntil = Date.now() + 60000; this.view.feedback = '验证码已发送，请查看短信';
    } catch (error) { if (token === this.generation) this.error(error as Error); }
    finally { if (token === this.generation) { this.view.busy = false; this.publish(); } }
  }
  async logout(): Promise<void> {
    if (this.view.busy) return;
    const user = this.view.user; this.view.busy = true; this.publish();
    try {
      await AuthStore.clear(); this.view.user = undefined; this.view.feedback = '已退出登录'; this.publish();
      if (user && PrivacyConsent.isAccepted()) {
        try { await this.api.request('users/logout', [], user.token); }
        catch (_) { this.view.feedback = '已退出本机登录；服务端退出未确认'; }
      }
    } catch (error) { this.error(error as Error); }
    finally { this.view.busy = false; this.publish(); }
  }
  async revoke(): Promise<void> {
    this.cancel(); this.view.user = undefined; this.publish(); await AuthStore.clear();
  }
  cancel(): void { this.generation++; this.api.cancel(); this.view.busy = false; this.publish(); }
}
