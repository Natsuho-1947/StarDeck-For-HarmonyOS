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
          Row().width(3).height(10).backgroundColor('#2DC4E4')
          Text(this.largeMode ? 'POWER GRID / 电力分配' : 'POWER / 电力网格')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#69CFE6')
            .letterSpacing(1.1)
        }
        Blank()
        Text(`FREE ${this.remainingBudget()} · ${this.usedBudget}/${this.totalBudget}`)
          .fontSize(10)
          .fontColor('#2DC4E4')
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#0A1A26')
      .border({ width: { bottom: 1 }, color: '#1A3F54' })

      // Flat bar rows evenly distributed (zero clipping at any screen height!)
      Column({ space: this.largeMode ? 6 : 4 }) {
        ForEach(this.pools, (pool: PipPoolItem) => {
          Row({ space: this.largeMode ? 8 : 5 }) {
            Text(this.largeMode ? `${pool.short}` : pool.short)
              .width(this.largeMode ? 44 : 36)
              .fontSize(this.largeMode ? 11 : 10)
              .fontWeight(FontWeight.Bold)
              .fontColor(pool.powered ? '#89C2D4' : '#DF3E47')

            Row({ space: 2 }) {
              ForEach(this.buildIndices(pool.max), (level: number) => {
                Row()
                  .layoutWeight(1)
                  .height(this.largeMode ? 16 : 11)
                  .backgroundColor(this.pipFill(pool, level))
                  .border({
                    width: { top: level <= pool.current ? 1.5 : 0.8 },
                    color: level <= pool.current ? '#A8ECFA' : '#183448'
                  })
              }, (level: number) => this.pipKey(pool, level))
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)

            Text(`${pool.current}/${pool.max}`)
              .width(28)
              .fontSize(9.5)
              .textAlign(TextAlign.End)
              .fontColor(pool.powered ? '#5D92A6' : '#DF3E47')

            if (this.canControl) {
              Button('-')
                .width(this.largeMode ? 32 : 24)
                .height(this.largeMode ? 30 : 22)
                .padding(0)
                .fontSize(this.largeMode ? 15 : 13)
                .fontWeight(FontWeight.Bold)
                .fontColor(pool.current > 0 ? '#9DD2E0' : '#355061')
                .backgroundColor('#0B1722')
                .borderRadius(0)
                .border({ width: 1, color: pool.current > 0 ? '#24526B' : '#142938' })
                .onClick(() => {
                  this.onAdjustPip(pool.id, -1);
                })

              Button('+')
                .width(this.largeMode ? 32 : 24)
                .height(this.largeMode ? 30 : 22)
                .padding(0)
                .fontSize(this.largeMode ? 15 : 13)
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
          .padding({ left: 8, right: 6 })
          .backgroundColor('#03080D')
          .border({ width: 1, color: '#143044' })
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
