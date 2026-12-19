// SPDX-License-Identifier: GPL-3.0-or-later
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AccountConfig } from './AccountConfig';

export class PrivacyConsent {
  private static prefs?: preferences.Preferences;
  private static accepted: boolean = false;
  static isAccepted(): boolean { return PrivacyConsent.accepted; }
  static async initialize(context: common.UIAbilityContext): Promise<void> {
    PrivacyConsent.accepted = false;
    PrivacyConsent.prefs = await preferences.getPreferences(context, { name: 'privacy_consent' });
    PrivacyConsent.accepted = PrivacyConsent.prefs.getSync('version', 0) === AccountConfig.POLICY_VERSION;
  }
  static async accept(): Promise<void> {
    if (!PrivacyConsent.prefs) throw new Error('隐私设置尚未就绪，请重新打开应用');
    PrivacyConsent.accepted = false;
    try {
      await PrivacyConsent.prefs.put('version', AccountConfig.POLICY_VERSION);
      await PrivacyConsent.prefs.flush();
      PrivacyConsent.accepted = true;
    } catch (_) {
      try { await PrivacyConsent.prefs.delete('version'); await PrivacyConsent.prefs.flush(); } catch (_) {}
      throw new Error('无法保存同意记录，请重试');
    }
  }
  static async revoke(): Promise<void> {
    PrivacyConsent.accepted = false;
    if (!PrivacyConsent.prefs) return;
    await PrivacyConsent.prefs.delete('version'); await PrivacyConsent.prefs.flush();
  }
}
