// SPDX-License-Identifier: GPL-3.0-or-later
import { AuthApi, AuthField } from '../account/AuthApi';
import { AuthData } from '../account/AuthCodec';
import { AccountConfig } from '../account/AccountConfig';

export class AppNotice {
  id: string = '';
  title: string = '';
  content: string = '';
  updatedAt: number = 0;
}
interface NoticeWire {
  id?: string;
  title?: string;
  content?: string;
  updated_at?: number;
}
interface NoticeData extends AuthData {
  server_time?: number;
  items?: NoticeWire[];
}
export class NoticeApi {
  private api: AuthApi = new AuthApi();
  cancel(): void { this.api.cancel(); }
  async load(): Promise<AppNotice[]> {
    const response = await this.api.request('notices/index', [
      new AuthField('app_id', AccountConfig.APP_ID),
      new AuthField('platform', 'harmonyos')
    ]);
    const data = response.data as NoticeData;
    if (!data || !Array.isArray(data.items)) throw new Error('公告列表格式不正确');
    const seen: Set<string> = new Set<string>();
    const items: AppNotice[] = [];
    data.items.forEach((wire: NoticeWire) => {
      if (!wire || typeof wire.id !== 'string' || !wire.id || typeof wire.title !== 'string' || !wire.title ||
        typeof wire.content !== 'string' || wire.content.length > 200000 || seen.has(wire.id)) return;
      seen.add(wire.id);
      const item = new AppNotice();
      item.id = wire.id; item.title = wire.title; item.content = wire.content;
      item.updatedAt = typeof wire.updated_at === 'number' && Number.isFinite(wire.updated_at) ? wire.updated_at : 0;
      items.push(item);
    });
    return items.slice(0, 50);
  }
}
export class NoticeStore {
  private static selected?: AppNotice;
  static set(notice: AppNotice): void { NoticeStore.selected = notice; }
  static get(): AppNotice | undefined { return NoticeStore.selected; }
}
