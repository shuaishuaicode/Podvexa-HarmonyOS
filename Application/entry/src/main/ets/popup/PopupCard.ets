// SPDX-License-Identifier: GPL-3.0-or-later
import { PodState, modelName } from '../model/Pods';
import { syncTime } from '../display/DisplayStore';
import { PopupSkin, PopupSkins } from './PopupSkins';
import { PodArtwork } from './PodArtwork';
function tint(color: string, alpha: string): string { return '#' + alpha + color.slice(1); }

@Component
struct PopupBattery {
  @Prop skinId: string = PopupSkins.DEFAULT_ID;
  @Prop label: string = '';
  @Prop level: number = -1;
  @Prop charging: boolean = false;
  private skin(): PopupSkin { return PopupSkins.resolve(this.skinId); }
  private color(): string { return this.level < 0 ? this.skin().secondary : this.level <= 10 ? this.skin().critical : this.level <= 20 ? this.skin().warning : this.skin().accent; }
  build() {
    Column({ space: 5 }) {
      Text(this.label).fontSize(12).fontColor(this.skin().secondary)
      if (this.skin().batteryStyle === 'RING') {
        Stack() {
          Progress({ value: Math.max(0, this.level), total: 100, type: ProgressType.Ring }).width(70).height(70)
            .style({ strokeWidth: 3 }).color(this.color()).backgroundColor(tint(this.skin().secondary, '29'))
          Text((this.charging && this.level >= 0 ? 'ϟ ' : '') + (this.level < 0 ? '—' : `${this.level}%`))
            .fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground)
        }
      } else {
        Text((this.charging && this.level >= 0 ? 'ϟ ' : '') + (this.level < 0 ? '—' : `${this.level}%`))
          .fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground)
        Progress({ value: Math.max(0, this.level), total: 100, type: ProgressType.Linear }).width(46).height(4)
          .color(this.color()).backgroundColor(tint(this.skin().secondary, '33'))
      }
    }.width('100%').padding({ top: 10, bottom: 10 })
      .backgroundColor(this.skin().batteryStyle === 'PILL' ? tint(this.skin().secondary, '12') : Color.Transparent)
      .borderRadius(16).border({ width: this.skin().batteryStyle === 'PILL' ? 1 : 0, color: tint(this.skin().accent, '2E') })
      .accessibilityText(`${this.label} ${this.level < 0 ? '未知电量' : this.level + '%'}${this.charging ? '，充电中' : ''}`)
  }
}
@Component
export struct PopupHero {
  @Prop skinId: string = PopupSkins.DEFAULT_ID;
  @Prop model: number = 0;
  @State private heroWidth: number = 320;
  private skin(): PopupSkin { return PopupSkins.resolve(this.skinId); }
  private pro(): boolean { return [0x0e20, 0x1420, 0x2420, 0x2720].includes(this.model); }
  private artwork(): Resource { return PodArtwork.popup(this.model); }
  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.skin().background) { Image(this.skin().background).width('100%').height('100%').objectFit(ImageFit.Cover) }
      Image(this.skin().decoration).width('100%').height('100%').objectFit(ImageFit.Fill)
      Stack({ alignContent: Alignment.Top }) {
        Image(this.artwork()).width('100%').height(this.pro() ? this.heroWidth : '100%').objectFit(ImageFit.Contain)
          .fillColor(this.skin().foreground)
          .offset({ y: this.pro() ? -this.heroWidth * 256 / 2048 : 0 })
      }.width('84%').height('94%').clip(true).margin({ top: '3%' })
        .scale({ x: this.skin().scale, y: this.skin().scale })
        .translate({ x: this.heroWidth / 0.84 * this.skin().offset })
    }.width('100%').aspectRatio(1.45).clip(true)
      .onAreaChange((_old: Area, value: Area) => { this.heroWidth = Number(value.width) * 0.84; })
  }
}
@Component
export struct PopupCard {
  @Prop skinId: string = PopupSkins.DEFAULT_ID;
  @Prop pod: PodState = new PodState();
  @Prop connected: boolean = false;
  @Prop preview: boolean = false;
  @Prop source: string = '';
  @Prop showActions: boolean = false;
  onClose: () => void = () => {};
  onSettings: () => void = () => {};
  private skin(): PopupSkin { return PopupSkins.resolve(this.skinId); }
  private statusText(): string {
    return this.preview ? '皮肤预览' : this.connected ? '控制通道已连接' : this.pod.batteryAt > 0 ? '最近电量记录' : '等待耳机数据';
  }
  @Builder
  batteryDivider() {
    Divider().vertical(true).height(56).strokeWidth(1)
      .color(tint(this.skin().foreground, '0F')).margin({ top: 2 })
  }
  build() {
    Column({ space: 0 }) {
      Rect().width(30).height(4).radius(2).fill(this.skin().secondary).opacity(0.28).margin({ top: 9, bottom: 5 })
      Row({ space: 8 }) {
        Image($r('app.media.popup_sprout')).width(28).height(28).fillColor(this.skin().decorationColor)
        Column({ space: 1 }) {
          Text('Podvexa').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.skin().foreground).width('100%')
          Text(this.preview ? '皮肤预览 · 示例电量' : '你的 AirPods 伴侣').fontSize(10).fontColor(this.skin().secondary).width('100%')
        }.layoutWeight(1)
        Button('×').fontSize(23).width(30).height(30).padding(0).backgroundColor(tint(this.skin().secondary, '12')).fontColor(this.skin().secondary)
          .accessibilityText('关闭弹窗').onClick(() => { this.onClose(); })
      }.padding({ left: 22, right: 14 }).width('100%')
      Text(this.pod.name || modelName(this.pod.model)).fontSize(25).lineHeight(30).fontWeight(FontWeight.Bold)
        .fontColor(this.skin().foreground).maxLines(2).textAlign(TextAlign.Center).margin({ top: 16 }).padding({ left: 22, right: 22 })
      Row({ space: 5 }) {
        if (this.connected) {
          Text('✓').fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.skin().accent)
            .width(20).height(20).textAlign(TextAlign.Center)
            .backgroundColor(tint(this.skin().accent, '1A')).borderRadius(10)
        }
        Text(this.statusText()).fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(this.connected ? this.skin().accent : this.skin().secondary)
      }.height(20).alignItems(VerticalAlign.Center).margin({ top: 3, bottom: 12 })
      if (!this.preview && this.pod.model === 0) {
        Text('未识别型号 · 请在设置中选择实际型号').fontSize(11).fontColor(this.skin().warning)
          .margin({ top: -6, bottom: 8 })
      }
      PopupHero({ skinId: this.skinId, model: this.pod.model })
      Text(this.preview ? '示例电量' : this.pod.batteryAt > 0 ? syncTime(this.pod.batteryAt) : '请打开耳机盒，并在设备页扫描').fontSize(12).fontColor(this.connected ? this.skin().accent : this.skin().secondary)
        .margin({ top: 4, bottom: 16 })
      if (!this.preview && this.source && this.pod.batteryAt > 0) {
        Text(this.source + ' · 电量以最近一次同步为准').fontSize(10).fontColor(this.skin().secondary).margin({ bottom: 8 })
      }
      Row({ space: this.skin().batteryStyle === 'BAR' ? 0 : 8 }) {
        PopupBattery({ skinId: this.skinId, label: this.pod.single ? '耳机' : '左耳', level: this.pod.left, charging: this.pod.leftCharging }).layoutWeight(1)
        if (!this.pod.single) {
          if (this.skin().batteryStyle === 'BAR') { this.batteryDivider() }
          PopupBattery({ skinId: this.skinId, label: '充电盒', level: this.pod.caseBattery, charging: this.pod.caseCharging }).layoutWeight(1)
          if (this.skin().batteryStyle === 'BAR') { this.batteryDivider() }
          PopupBattery({ skinId: this.skinId, label: '右耳', level: this.pod.right, charging: this.pod.rightCharging }).layoutWeight(1)
        }
      }.padding({ left: 20, right: 20, bottom: this.showActions ? 12 : 22 }).width('100%')
      if (this.showActions) {
        Row({ space: 8 }) {
          Button('设置').layoutWeight(1).height(38).fontSize(14).fontWeight(FontWeight.Medium)
            .backgroundColor(tint(this.skin().secondary, '1F')).fontColor(this.skin().foreground)
            .onClick(() => { this.onSettings(); })
          Button('关闭').layoutWeight(1).height(38).fontSize(14).fontWeight(FontWeight.Medium)
            .backgroundColor(tint(this.skin().accent, '26')).fontColor(this.skin().accent)
            .onClick(() => { this.onClose(); })
        }.padding({ left: 20, right: 20, bottom: 20 }).width('100%')
      }
    }.width('100%').backgroundColor(this.skin().surface).borderRadius(this.skin().radius).clip(true)
      .constraintSize({ maxWidth: 400 })
  }
}
