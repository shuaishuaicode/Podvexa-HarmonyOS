import { AuthApi, AuthField } from '../account/AuthApi';
import { AuthData } from '../account/AuthCodec';
import { AccountConfig } from '../account/AccountConfig';
import { PopupSkins } from './PopupSkins';

export class PopupProduct {
  product_id: string = '';
  skin_key: string = PopupSkins.DEFAULT_ID;
  name: string = '经典';
  access_state: string = 'free';
  price_cents: number = 0;
  can_use: boolean = true;
  free_end: number | null = null;
}
interface CatalogData extends AuthData { server_time: number; items: PopupProduct[]; }
export class PopupCatalogApi {
  private api: AuthApi = new AuthApi();
  private offsetSeconds: number = 0;
  cancel(): void { this.api.cancel(); }
  async load(): Promise<PopupProduct[]> {
    const response = await this.api.request('skins/index', [new AuthField('app_id', AccountConfig.APP_ID), new AuthField('platform', 'harmonyos')]);
    const data = response.data as CatalogData;
    if (!data || !Array.isArray(data.items) || !Number.isFinite(data.server_time)) throw new Error('皮肤列表格式不正确');
    this.offsetSeconds = data.server_time - Math.floor(Date.now() / 1000);
    const seen: Set<string> = new Set<string>();
    const products = data.items.filter((p: PopupProduct) => {
      if (!p || typeof p.skin_key !== 'string' || typeof p.name !== 'string' || !p.name ||
        typeof p.product_id !== 'string' || typeof p.can_use !== 'boolean' || !Number.isInteger(p.price_cents) || p.price_cents < 0 ||
        !['free', 'limited_free', 'paid'].includes(p.access_state) ||
        (p.free_end !== null && !Number.isFinite(p.free_end)) || seen.has(p.skin_key) ||
        !PopupSkins.all.some((skin) => skin.id === p.skin_key)) return false;
      seen.add(p.skin_key); return true;
    });
    if (!products.some((p: PopupProduct) => p.skin_key === PopupSkins.DEFAULT_ID)) products.unshift(new PopupProduct());
    return products;
  }
  canApply(product?: PopupProduct): boolean {
    if (!product) return false;
    if (product.skin_key === PopupSkins.DEFAULT_ID) return true;
    return product.can_use && ['free', 'limited_free'].includes(product.access_state) &&
      (product.free_end === null || Math.floor(Date.now() / 1000) + this.offsetSeconds < product.free_end);
  }
  label(product: PopupProduct): string {
    if (product.access_state === 'paid' || !this.canApply(product)) return '¥' + (product.price_cents / 100).toFixed(2) + ' · 购买待开放';
    return product.access_state === 'limited_free' ? '限时免费' : '免费';
  }
}
