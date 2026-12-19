@Component
export struct BatteryCell {
  @Prop label: string = '';
  @Prop level: number = -1;
  @Prop charging: boolean = false;
  @Prop stale: boolean = false;
  build() {
    Column({ space: 8 }) {
      Stack() {
        Progress({ value: this.level < 0 ? 0 : this.level, total: 100, type: ProgressType.Ring })
          .width(52).height(52).color(this.level <= 20 ? '#FFB454' : '#35D892')
          .style({ strokeWidth: 4 }).backgroundColor('#343438')
        Text(this.charging && this.level >= 0 ? 'ϟ' : this.label === '充电盒' ? '▰' : '♪')
          .fontSize(22).fontColor('#EFEFF1')
      }
      Text(this.level < 0 ? '—' : `${this.level}%`).fontSize(21).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
      Text(this.label + (this.stale ? ' · 上次' : '')).fontSize(12).fontColor('#A5A5AE')
    }.layoutWeight(1).padding({ top: 10, bottom: 12 })
      .accessibilityText(`${this.label} ${this.level < 0 ? '暂无电量' : this.level + '%'}${this.charging ? '，充电中' : ''}`)
  }
}
