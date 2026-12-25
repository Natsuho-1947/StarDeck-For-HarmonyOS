import { PipPoolItem } from '../models/TelemetryModels';

@Component
export struct PowerPipsPanel {
  @Prop pools: PipPoolItem[] = [];
  @Prop totalBudget: number = 12;
  @Prop usedBudget: number = 0;
  @Prop canControl: boolean = false;
  @Prop isDebugMode: boolean = false;
  onSetPip: (poolId: string, target: number) => void = (_poolId: string, _target: number) => {};
  onAdjustPip: (poolId: string, delta: number) => void = (_poolId: string, _delta: number) => {};

  private buildIndices(maxPips: number): number[] {
    const out: number[] = [];
    for (let i = 1; i <= maxPips; i++) {
      out.push(i);
    }
    return out;
  }

  private pipColor(pool: PipPoolItem, level: number): string {
    if (level > pool.current) {
      return level <= pool.baseRequired ? '#1E293B' : '#11161F';
    }
    // Base Segment pips render pure white for instant visual anchor
    if (level <= pool.baseRequired) {
      return '#FFFFFF';
    }
    // High load / max segment renders amber warning accent
    if (pool.tempPct >= 72 || level === pool.max) {
      return '#F59E0B';
    }
    return '#22D3EE';
  }

  private remainingBudget(): number {
    const left: number = this.totalBudget - this.usedBudget;
    return left > 0 ? left : 0;
  }

  private rowKey(pool: PipPoolItem): string {
    const rem: number = this.remainingBudget() > 0 ? 1 : 0;
    const ctrl: number = this.canControl ? 1 : 0;
    return `${pool.id}-${pool.max}-${pool.current}-${pool.powered ? 1 : 0}-${Math.round(pool.tempPct)}-${rem}-${ctrl}`;
  }

  private pipKey(pool: PipPoolItem, level: number): string {
    const active: number = level <= pool.current ? 1 : 0;
    const hot: number = pool.tempPct >= 72 ? 1 : 0;
    return `${pool.id}-${pool.max}-${level}-${active}-${hot}`;
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('POWER PIPS · 资源网络')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E2E8F0')
          .letterSpacing(0.8)

        if (this.isDebugMode) {
          Text('DEBUG')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#000000')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor('#F59E0B')
            .borderRadius(6)
        }

        Blank()

        Text(`余 ${this.remainingBudget()} · ${this.usedBudget}/${this.totalBudget}`)
          .fontSize(11)
          .fontColor(this.canControl ? '#22D3EE' : '#94A3B8')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#141A24')
          .borderRadius(8)
      }
      .width('100%')

      Column({ space: 8 }) {
        ForEach(this.pools, (pool: PipPoolItem) => {
          Column({ space: 6 }) {
            Row() {
              Row({ space: 6 }) {
                Circle({ width: 7, height: 7 })
                  .fill(pool.powered ? '#22D3EE' : '#EF4444')
                Text(pool.label)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                Text(pool.powered ? `${pool.current}/${pool.max}` : 'OFFLINE')
                  .fontSize(11)
                  .fontColor(pool.powered ? '#94A3B8' : '#F87171')
              }

              Blank()

              Text(`T ${pool.tempPct.toFixed(0)}%`)
                .fontSize(11)
                .fontColor(pool.tempPct >= 72 ? '#F59E0B' : '#64748B')
            }
            .width('100%')

            // Left: adaptive pip bar (scales smoothly from 2 up to 12+ pips)
            // Right: dedicated - / + stepper buttons using delta to avoid stale closures
            Row({ space: 8 }) {
              Row({ space: pool.max > 8 ? 3 : 5 }) {
                ForEach(this.buildIndices(pool.max), (level: number) => {
                  Row()
                    .layoutWeight(1)
                    .height(level <= pool.baseRequired ? 24 : 20)
                    .borderRadius(pool.max > 8 ? 4 : 6)
                    .backgroundColor(this.pipColor(pool, level))
                    .border({
                      width: level <= pool.baseRequired ? 1.2 : 0.8,
                      color: level <= pool.current ? '#FFFFFF22' : '#334155'
                    })
                    .onClick(() => {
                      if (!this.canControl || pool.max > 8) {
                        return;
                      }
                      const nextTarget: number = (level === pool.current && level > 0) ? level - 1 : level;
                      this.onSetPip(pool.id, nextTarget);
                    })
                }, (level: number) => this.pipKey(pool, level))
              }
              .layoutWeight(1)
              .alignItems(VerticalAlign.Center)

              if (this.canControl) {
                Row({ space: 6 }) {
                  Button('-')
                    .width(34)
                    .height(34)
                    .padding(0)
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(pool.current > 0 ? '#FFFFFF' : '#475569')
                    .backgroundColor(pool.current > 0 ? '#1A2332' : '#0E1219')
                    .borderRadius(9)
                    .border({ width: 1, color: pool.current > 0 ? '#334155' : '#18202C' })
                    .onClick(() => {
                      this.onAdjustPip(pool.id, -1);
                    })

                  Button('+')
                    .width(34)
                    .height(34)
                    .padding(0)
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor((pool.current < pool.max && this.remainingBudget() > 0) ? '#000000' : '#475569')
                    .backgroundColor((pool.current < pool.max && this.remainingBudget() > 0) ? '#FFFFFF' : '#0E1219')
                    .borderRadius(9)
                    .border({
                      width: 1,
                      color: (pool.current < pool.max && this.remainingBudget() > 0) ? '#FFFFFF' : '#18202C'
                    })
                    .onClick(() => {
                      this.onAdjustPip(pool.id, 1);
                    })
                }
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ left: 12, right: 10, top: 10, bottom: 10 })
          .backgroundColor('#090C12')
          .borderRadius(12)
          .border({ width: 1, color: '#1E2633' })
        }, (pool: PipPoolItem) => this.rowKey(pool))
      }
      .width('100%')

      Text('白格为 Base Segment（保活最低格），青格为增益格，琥珀为高负载；配件格数 > 8 时建议直接用右侧 - / + 步进调整。')
        .fontSize(11)
        .fontColor('#64748B')
        .lineHeight(16)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#0D1118')
    .borderRadius(18)
    .border({ width: 1, color: '#1B2330' })
  }
}
