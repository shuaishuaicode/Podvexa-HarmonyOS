// SPDX-License-Identifier: GPL-3.0-or-later
import { PopupSkins, PopupSkin } from '../popup/PopupSkins';
import { PodArtwork } from '../popup/PodArtwork';

let storage = new LocalStorage();

@Entry(storage)
@Component
struct PodsWidget {
  @LocalStorageProp('name') private name: string = '我的 AirPods';
  @LocalStorageProp('skinId') private skinId: string = PopupSkins.DEFAULT_ID;
  @LocalStorageProp('left') private left: string = '—';
  @LocalStorageProp('right') private right: string = '—';
  @LocalStorageProp('caseBattery') private caseBattery: string = '—';
  @LocalStorageProp('single') private single: boolean = false;
  @LocalStorageProp('model') private model: number = 0;
  @LocalStorageProp('syncText') private syncText: string = '打开 Podvexa 开始使用';
  private skin(): PopupSkin { return PopupSkins.resolve(this.skinId); }
  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.skin().background) { Image(this.skin().background).width('100%').height('100%').objectFit(ImageFit.Cover).opacity(0.18) }
      Image(this.skin().decoration).width('100%').height('100%').objectFit(ImageFit.Fill).opacity(0.6)
      Column({ space: 4 }) {
        Row({ space: 5 }) {
          Image($r('app.media.popup_sprout')).width(18).height(18).fillColor(this.skin().accent)
          Text('Podvexa').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.skin().secondary).layoutWeight(1)
          Image(PodArtwork.device(this.model)).width(22).height(22).objectFit(ImageFit.Contain).fillColor(this.skin().accent)
          Text('›').fontSize(18).fontColor(this.skin().secondary)
        }.width('100%')
        Text(this.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 4 }) {
          Column({ space: 2 }) {
            Text(this.single ? '耳机' : '左耳').fontSize(10).fontColor(this.skin().secondary).maxLines(1)
            Text(this.left).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).maxLines(1).minFontSize(11).maxFontSize(18)
          }.layoutWeight(1).justifyContent(FlexAlign.Center)
          if (!this.single) {
            Column({ space: 2 }) {
              Text('右耳').fontSize(10).fontColor(this.skin().secondary).maxLines(1)
              Text(this.right).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).maxLines(1).minFontSize(11).maxFontSize(18)
            }.layoutWeight(1).justifyContent(FlexAlign.Center)
            Column({ space: 2 }) {
              Text('充电盒').fontSize(10).fontColor(this.skin().secondary).maxLines(1)
              Text(this.caseBattery).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).maxLines(1).minFontSize(11).maxFontSize(18)
            }.layoutWeight(1).justifyContent(FlexAlign.Center)
          }
        }.width('100%').layoutWeight(1)
        Text(this.syncText).fontSize(10).fontColor(this.skin().secondary).width('100%').maxLines(1).minFontSize(8).maxFontSize(10)
      }.width('100%').height('100%').padding(12)
    }.width('100%').height('100%').backgroundColor(this.skin().surface).borderRadius(22).clip(true)
      .onClick(() => {
        postCardAction(this, { action: 'router', abilityName: 'EntryAbility', params: { showPopup: true, displayEntry: 'widget' } });
      })
  }
}
