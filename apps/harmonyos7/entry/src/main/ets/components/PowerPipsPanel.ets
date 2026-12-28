import { PipPoolItem } from '../models/TelemetryModels';
import { triggerHapticTick } from '../utils/Haptics';

@Component
export struct PowerPipsPanel {
  @Prop pools: PipPoolItem[] = [];
  @Prop totalBudget: number = 16;
  @Prop usedBudget: number = 14;
  @Prop canControl: boolean = true;
  @Prop largeMode: boolean = false;
  @Prop disabledIds: string[] = [];
  onAdjustPip: (poolId: string, delta: number) => void = (_poolId: string, _delta: number) => {};

  private buildIndices(maxPips: number): number[] {
    const out: number[] = [];
    for (let i = 1; i <= maxPips; i++) {
      out.push(i);
    }
    return out;
  }

  private isDisabled(poolId: string): boolean {
    return this.disabledIds.indexOf(poolId) !== -1;
  }

  private remainingBudget(): number {
    const left: number = this.totalBudget - this.usedBudget;
    return left > 0 ? left : 0;
  }

  private rowKey(pool: PipPoolItem): string {
    const remFlag: number = this.remainingBudget() > 0 ? 1 : 0;
    const disFlag: number = this.isDisabled(pool.id) ? 1 : 0;
    return `${pool.id}-${pool.max}-${pool.current}-${pool.powered ? 1 : 0}-${disFlag}-${remFlag}-${this.canControl ? 1 : 0}-${this.largeMode ? 1 : 0}`;
  }

  private pipKey(pool: PipPoolItem, level: number): string {
    const disFlag: number = this.isDisabled(pool.id) ? 1 : 0;
    return `${pool.id}-${pool.max}-${level}-${level <= pool.current ? 1 : 0}-${disFlag}`;
  }

  private pipFill(pool: PipPoolItem, level: number): string {
    if (this.isDisabled(pool.id)) {
      return '#080D13';
    }
    if (level > pool.current) {
      return '#0B1622';
    }
    if (level <= pool.baseRequired) {
      return '#2DC4E4';
    }
    if (level === pool.max) {
      return '#E89A2C';
    }
    return '#1B8AA8';
  }

  build() {
    Column() {
      // Panel header strip
      Row() {
        Row({ space: 6 }) {
          Row().width(4).height(12).backgroundColor('#2DC4E4')
          Text(this.canControl
            ? (this.largeMode ? 'POWER GRID / 电力分配' : 'POWER / 电力网格')
            : (this.largeMode ? 'POWER STATUS / 开关镜像' : 'POWER / 开关镜像'))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.2)
        }
        Blank()
        Text(this.canControl
          ? `FREE ${this.remainingBudget()} · ${this.usedBudget}/${this.totalBudget}`
          : `V1 BOOL · ${this.usedBudget}/${this.totalBudget} ON`)
          .fontSize(11.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.canControl ? '#2DC4E4' : '#E89A2C')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })

      // Flat bar rows evenly filling the entire panel with zero wasted gap
      Column({ space: 4 }) {
        ForEach(this.pools, (pool: PipPoolItem) => {
          Row({ space: this.largeMode ? 10 : 6 }) {
            Text(this.largeMode ? `${pool.short} ${pool.label}` : pool.short)
              .width(this.largeMode ? 76 : 44)
              .fontSize(this.largeMode ? 13 : 11.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isDisabled(pool.id) ? '#445764' : (pool.powered ? '#A2D8EA' : '#DF3E47'))

            Row({ space: 3 }) {
              ForEach(this.buildIndices(pool.max), (level: number) => {
                Row()
                  .layoutWeight(1)
                  .height(this.largeMode ? 28 : 18)
                  .backgroundColor(this.pipFill(pool, level))
                  .border({
                    width: { top: (!this.isDisabled(pool.id) && level <= pool.current) ? 1.8 : 0.8 },
                    color: this.isDisabled(pool.id)
                      ? '#12202B'
                      : (level <= pool.current ? '#B8EFFB' : '#1A384D')
                  })
              }, (level: number) => this.pipKey(pool, level))
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)

            Text(this.isDisabled(pool.id) ? 'OFF' : `${pool.current}/${pool.max}`)
              .width(34)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .textAlign(TextAlign.End)
              .fontColor(this.isDisabled(pool.id) ? '#6B4246' : (pool.powered ? '#7CB4C9' : '#DF3E47'))

            if (this.canControl) {
              Button('-')
                .width(this.largeMode ? 42 : 30)
                .height(this.largeMode ? 40 : 28)
                .padding(0)
                .fontSize(this.largeMode ? 18 : 16)
                .fontWeight(FontWeight.Bold)
                .fontColor((!this.isDisabled(pool.id) && pool.current > 0) ? '#A8DCEB' : '#2E404C')
                .backgroundColor(this.isDisabled(pool.id) ? '#060B10' : '#0B1722')
                .borderRadius(0)
                .border({
                  width: 1,
                  color: (!this.isDisabled(pool.id) && pool.current > 0) ? '#2B617D' : '#111E28'
                })
                .onClick(() => {
                  if (!this.isDisabled(pool.id)) {
                    triggerHapticTick(12);
                    this.onAdjustPip(pool.id, -1);
                  }
                })

              Button('+')
                .width(this.largeMode ? 42 : 30)
                .height(this.largeMode ? 40 : 28)
                .padding(0)
                .fontSize(this.largeMode ? 18 : 16)
                .fontWeight(FontWeight.Bold)
                .fontColor((!this.isDisabled(pool.id) && pool.current < pool.max && this.remainingBudget() > 0) ? '#E0F7FC' : '#2E404C')
                .backgroundColor((!this.isDisabled(pool.id) && pool.current < pool.max && this.remainingBudget() > 0) ? '#13374A' : '#060B10')
                .borderRadius(0)
                .border({
                  width: 1,
                  color: (!this.isDisabled(pool.id) && pool.current < pool.max && this.remainingBudget() > 0) ? '#2DC4E4' : '#111E28'
                })
                .onClick(() => {
                  if (!this.isDisabled(pool.id)) {
                    triggerHapticTick(12);
                    this.onAdjustPip(pool.id, 1);
                  }
                })
            }
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 10, right: 8 })
          .backgroundColor(this.isDisabled(pool.id) ? '#020508' : '#03080D')
          .opacity(this.isDisabled(pool.id) ? 0.52 : 1.0)
          .border({ width: 1, color: this.isDisabled(pool.id) ? '#0F1B24' : '#143044' })
          .alignItems(VerticalAlign.Center)
        }, (pool: PipPoolItem) => this.rowKey(pool))
      }
      .layoutWeight(1)
      .width('100%')
      .padding(6)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }
}
