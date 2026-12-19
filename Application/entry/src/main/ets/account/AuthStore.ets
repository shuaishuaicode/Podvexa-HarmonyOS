// SPDX-License-Identifier: GPL-3.0-or-later
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AuthCodec, AuthUser, AuthFailure } from './AuthCodec';

export class AuthStore {
  private static queryMap(): asset.AssetMap {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('podvexa_auth_v1'));
    return query;
  }
  static async load(): Promise<AuthUser | undefined> {
    const query = AuthStore.queryMap(); query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const records = await asset.query(query);
      if (records.length === 0) return undefined;
      const bytes = records[0].get(asset.Tag.SECRET) as Uint8Array;
      const user = JSON.parse(new util.TextDecoder().decodeToString(bytes)) as AuthUser;
      return AuthCodec.user({ userinfo: user });
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) return undefined;
      // Corrupt/expired secrets are removed; unavailable system storage is surfaced.
      if (error instanceof AuthFailure || error instanceof SyntaxError) { await AuthStore.clear(); return undefined; }
      throw new Error('无法读取系统安全存储，请解锁设备后重试');
    }
  }
  static async save(user: AuthUser): Promise<void> {
    const attributes = AuthStore.queryMap();
    attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(JSON.stringify(user)));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    // IS_PERSISTENT requires ohos.permission.STORE_PERSISTENT_DATA even when set
    // to false. Omitting the tag keeps the default (not persistent across uninstall).
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    try { await asset.add(attributes); }
    catch (_) { throw new Error('无法安全保存登录状态，请解锁设备后重试'); }
  }
  static async clear(): Promise<void> {
    try { await asset.remove(AuthStore.queryMap()); }
    catch (error) { if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('无法清除系统登录凭据，请重试'); }
  }
}
