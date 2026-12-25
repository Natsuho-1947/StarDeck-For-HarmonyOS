import { PipPoolItem } from '../models/TelemetryModels';

@Component
export struct PowerPipsPanel {
  @Prop pools: PipPoolItem[] = [];
  @Prop totalBudget: number = 16;
  @Prop usedBudget: number = 14;
  @Prop canControl: boolean = true;
  @Prop largeMode: boolean = false;
  onAdjustPip: (poolId: string, delta: number) => void = (_poolId: string, _delta: number) => {};

  private buildIndices(maxPips: number): number[] {
    const out: number[] = [];
    for (let i = 1; i <= maxPips; i++) {
      out.push(i);
    }
    return out;
  }

  private remainingBudget(): number {
    const left: number = this.totalBudget - this.usedBudget;
    return left > 0 ? left : 0;
  }

  private rowKey(pool: PipPoolItem): string {
    const remFlag: number = this.remainingBudget() > 0 ? 1 : 0;
    return `${pool.id}-${pool.max}-${pool.current}-${pool.powered ? 1 : 0}-${remFlag}-${this.canControl ? 1 : 0}-${this.largeMode ? 1 : 0}`;
  }

  private pipKey(pool: PipPoolItem, level: number): string {
    return `${pool.id}-${pool.max}-${level}-${level <= pool.current ? 1 : 0}`;
  }

  private pipFill(pool: PipPoolItem, level: number): string {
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
          Text(this.largeMode ? 'POWER GRID / 电力分配' : 'POWER / 电力网格')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.2)
        }
        Blank()
        Text(`FREE ${this.remainingBudget()} · ${this.usedBudget}/${this.totalBudget}`)
          .fontSize(11.5)
          .fontWeight(FontWeight.Bold)
          .fontColor('#2DC4E4')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })

      // Flat bar rows evenly distributed (richer height for 14" FoldS)
      Column({ space: this.largeMode ? 8 : 6 }) {
        ForEach(this.pools, (pool: PipPoolItem) => {
          Row({ space: this.largeMode ? 10 : 6 }) {
            Text(this.largeMode ? `${pool.short} ${pool.label}` : pool.short)
              .width(this.largeMode ? 76 : 44)
              .fontSize(this.largeMode ? 13 : 11.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(pool.powered ? '#99D2E4' : '#DF3E47')

            Row({ space: 3 }) {
              ForEach(this.buildIndices(pool.max), (level: number) => {
                Row()
                  .layoutWeight(1)
                  .height(this.largeMode ? 24 : 16)
                  .backgroundColor(this.pipFill(pool, level))
                  .border({
                    width: { top: level <= pool.current ? 1.8 : 0.8 },
                    color: level <= pool.current ? '#B8EFFB' : '#1A384D'
                  })
              }, (level: number) => this.pipKey(pool, level))
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)

            Text(`${pool.current}/${pool.max}`)
              .width(34)
              .fontSize(11.5)
              .fontWeight(FontWeight.Bold)
              .textAlign(TextAlign.End)
              .fontColor(pool.powered ? '#7CB4C9' : '#DF3E47')

            if (this.canControl) {
              Button('-')
                .width(this.largeMode ? 40 : 30)
                .height(this.largeMode ? 38 : 28)
                .padding(0)
                .fontSize(this.largeMode ? 18 : 16)
                .fontWeight(FontWeight.Bold)
                .fontColor(pool.current > 0 ? '#A8DCEB' : '#355061')
                .backgroundColor('#0B1722')
                .borderRadius(0)
                .border({ width: 1, color: pool.current > 0 ? '#2B617D' : '#142938' })
                .onClick(() => {
                  this.onAdjustPip(pool.id, -1);
                })

              Button('+')
                .width(this.largeMode ? 40 : 30)
                .height(this.largeMode ? 38 : 28)
                .padding(0)
                .fontSize(this.largeMode ? 18 : 16)
                .fontWeight(FontWeight.Bold)
                .fontColor((pool.current < pool.max && this.remainingBudget() > 0) ? '#E0F7FC' : '#355061')
                .backgroundColor((pool.current < pool.max && this.remainingBudget() > 0) ? '#13374A' : '#0B1722')
                .borderRadius(0)
                .border({
                  width: 1,
                  color: (pool.current < pool.max && this.remainingBudget() > 0) ? '#2DC4E4' : '#142938'
                })
                .onClick(() => {
                  this.onAdjustPip(pool.id, 1);
                })
            }
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 10, right: 8 })
          .backgroundColor('#03080D')
          .border({ width: 1, color: '#143044' })
          .alignItems(VerticalAlign.Center)
        }, (pool: PipPoolItem) => this.rowKey(pool))
      }
      .layoutWeight(1)
      .width('100%')
      .padding(8)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#060D15')
    .border({ width: 1, color: '#1B4358' })
  }
}
