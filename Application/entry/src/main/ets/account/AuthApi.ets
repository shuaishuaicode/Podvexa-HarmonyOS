// SPDX-License-Identifier: GPL-3.0-or-later
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AccountConfig } from './AccountConfig';
import { PrivacyConsent } from './PrivacyConsent';
import { AuthCodec, AuthEnvelope, AuthFailure } from './AuthCodec';

interface AuthHeaders { 'Content-Type': string; token?: string; }
export class AuthField {
  key: string;
  value: string;
  constructor(key: string, value: string) { this.key = key; this.value = value; }
}
export class AuthApi {
  private requests: Set<http.HttpRequest> = new Set<http.HttpRequest>();
  private generation: number = 0;
  cancel(): void {
    this.generation++;
    this.requests.forEach((request: http.HttpRequest) => { request.destroy(); }); this.requests.clear();
  }
  async request(path: string, fields: AuthField[], token: string = ''): Promise<AuthEnvelope> {
    if (!PrivacyConsent.isAccepted()) throw new AuthFailure('请先同意隐私政策');
    if (!['users/login', 'users/register', 'sms/send', 'users/index', 'users/logout', 'skins/index', 'notices/index'].includes(path)) throw new AuthFailure('不支持的账号操作');
    const generation = this.generation;
    const request = http.createHttp(); this.requests.add(request);
    try {
      const form = fields.map((field: AuthField) => `${encodeURIComponent(field.key)}=${encodeURIComponent(field.value)}`).join('&');
      const headers: AuthHeaders = { 'Content-Type': 'application/x-www-form-urlencoded' };
      if (token) headers.token = token;
      const response = await request.request(`${AccountConfig.BASE_URL}/${path}`, {
        method: http.RequestMethod.POST, extraData: form,
        header: headers,
        expectDataType: http.HttpDataType.STRING, usingCache: false,
        connectTimeout: 10000, readTimeout: 15000, maxLimit: 262144, maxRedirects: 0
      });
      if (generation !== this.generation || !PrivacyConsent.isAccepted()) throw new AuthFailure('操作已取消');
      if (response.responseCode === 401 || response.responseCode === 403) throw new AuthFailure('登录已失效，请重新登录', response.responseCode);
      if (response.responseCode < 200 || response.responseCode >= 300) throw new AuthFailure(`账号服务暂不可用（${response.responseCode}）`);
      if (typeof response.result !== 'string') throw new AuthFailure('账号服务返回格式异常');
      const envelope = await AuthCodec.decode(response.result);
      if (generation !== this.generation || !PrivacyConsent.isAccepted()) throw new AuthFailure('操作已取消');
      if (envelope.code !== 1) throw new AuthFailure(envelope.msg?.slice(0, 200) || '操作未成功，请检查输入后重试', envelope.code);
      return envelope;
    } catch (error) {
      if (error instanceof AuthFailure) throw error;
      const code = (error as BusinessError).code;
      if (code === 2300028) throw new AuthFailure('连接超时，请检查网络后重试');
      if (code === 2300060) throw new AuthFailure('账号服务证书校验失败，请稍后重试');
      throw new AuthFailure('无法连接账号服务，请检查网络后重试');
    } finally { this.requests.delete(request); request.destroy(); }
  }
  static loginFields(): AuthField[] {
    return [...AuthApi.appFields(), new AuthField('login_platform', AccountConfig.LOGIN_PLATFORM),
      new AuthField('login_channel', AccountConfig.LOGIN_CHANNEL)];
  }
  static appFields(): AuthField[] {
    return [new AuthField('app_id', AccountConfig.APP_ID), new AuthField('apk_mark', AccountConfig.APP_MARK)];
  }
}
