// SPDX-License-Identifier: GPL-3.0-or-later
// Wire compatibility with CAPod AuthResponseCodec. No passwords are persisted.
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

export class AuthUser {
  id: number = 0;
  mobile: string = '';
  username: string = '';
  nickname: string = '';
  token: string = '';
  expiretime: number = 0;
}
export interface AuthData { userinfo?: AuthUser; }
export interface AuthEnvelope { code: number; msg?: string; data?: AuthData; }
export class AuthFailure extends Error {
  code: number;
  constructor(message: string, code: number = 0) { super(message); this.code = code; }
}
export class AuthCodec {
  static async decode(body: string): Promise<AuthEnvelope> {
    try {
      if (body.length > 262144) throw new Error('oversize');
      const outer = JSON.parse(body) as string | AuthEnvelope;
      let result: AuthEnvelope;
      if (typeof outer === 'string') {
        if (outer.length <= 16 || !/^[\x20-\x7e]{16}/.test(outer)) throw new Error('invalid key');
        const keyBytes = new util.TextEncoder().encodeInto(outer.slice(0, 16));
        const key = await cryptoFramework.createSymKeyGenerator('AES128').convertKey({ data: keyBytes });
        const cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
        const iv: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: { data: keyBytes } };
        await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, key, iv);
        const clear = await cipher.doFinal({ data: new util.Base64Helper().decodeSync(outer.slice(16)) });
        result = JSON.parse(new util.TextDecoder('utf-8', { fatal: true }).decodeToString(clear.data)) as AuthEnvelope;
      } else result = outer;
      if (!result || typeof result !== 'object' || typeof result.code !== 'number' || !Number.isInteger(result.code)) throw new Error('invalid envelope');
      if (result.msg !== undefined && typeof result.msg !== 'string') throw new Error('invalid message');
      return result;
    } catch (_) { throw new AuthFailure('账号服务响应格式异常，请稍后重试'); }
  }
  static user(data?: AuthData): AuthUser {
    const raw = data?.userinfo;
    if (!raw || !Number.isSafeInteger(raw.id) || raw.id <= 0 || typeof raw.token !== 'string' || !raw.token.trim() || raw.token.length > 8192 || /[\r\n]/.test(raw.token)) {
      throw new AuthFailure('账号服务未返回有效的登录凭据');
    }
    const user = new AuthUser(); user.id = raw.id; user.token = raw.token;
    user.mobile = typeof raw.mobile === 'string' ? raw.mobile : '';
    user.username = typeof raw.username === 'string' ? raw.username : '';
    user.nickname = typeof raw.nickname === 'string' ? raw.nickname : '';
    if (raw.expiretime !== undefined && (typeof raw.expiretime !== 'number' || !Number.isFinite(raw.expiretime) || raw.expiretime < 0)) throw new AuthFailure('账号有效期异常');
    user.expiretime = raw.expiretime || 0;
    if (AuthCodec.expired(user)) throw new AuthFailure('登录已过期，请重新登录', 401);
    return user;
  }
  static expired(user: AuthUser): boolean { return user.expiretime > 0 && user.expiretime <= Date.now() / 1000; }
  static validate(register: boolean, account: string, password: string, confirm: string, code: string, agreed: boolean): string {
    if (!agreed) return '请先阅读并同意用户协议和隐私政策';
    if (!account.trim()) return '请输入账号或手机号';
    if (register && !/^1[3-9]\d{9}$/.test(account.trim())) return '请输入有效的中国大陆手机号';
    if (!password) return '请输入密码';
    if (register && password.length < 6) return '密码至少需要 6 位';
    if (register && password !== confirm) return '两次输入的密码不一致';
    if (register && !/^\d{4,10}$/.test(code)) return '请输入有效的短信验证码';
    return '';
  }
}
