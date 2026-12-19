// SPDX-License-Identifier: GPL-3.0-or-later
import { PopupCard } from '../popup/PopupCard';
import { PopupRuntime } from '../popup/PopupRuntime';
import { PopupSkins } from '../popup/PopupSkins';
import { PodState } from '../model/Pods';

// Shared across routed pages: without this host a connection card opened while
// the user is in skin settings, a policy page, notice detail or account
// deletion would only set AppStorage and never become visible.
@Component
export struct PopupOverlay {
  @StorageLink('popupVisible') private popupVisible: boolean = false;
  @StorageLink('popupSkinId') private popupSkin: string = PopupSkins.DEFAULT_ID;
  @StorageLink('popupPod') private popupPod: PodState = new PodState();
  @StorageLink('displaySource') private displaySource: string = '';
  onSettings: () => void = () => {};
  build() {
    if (this.popupVisible) {
      Column() {
        Blank()
        Scroll() {
          PopupCard({ skinId: this.popupSkin, pod: this.popupPod, source: this.displaySource,
            connected: PopupRuntime.pods.ready && PopupRuntime.pods.selected.id === this.popupPod.id,
            showActions: true,
            onClose: () => { PopupRuntime.dismiss(); },
            onSettings: () => { this.onSettings(); } })
            .onClick(() => {})
        }.width('100%').constraintSize({ maxHeight: '86%' }).scrollBar(BarState.Off)
        Blank()
      }.width('100%').height('100%').padding({ left: 24, right: 24 })
        .backgroundColor('#59000000')
    }
  }
}
