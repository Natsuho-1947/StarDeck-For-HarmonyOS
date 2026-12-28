@Component
export struct SpeedLimiterWheel {
  @Prop limiterActive: boolean = false;
  @Prop displayLimit: string = '';
  @Prop accent: string = '#2DC4E4';
  @Prop slim: boolean = false;
  onStep: (direction: string, holdMs: number) => void = (_direction: string, _holdMs: number) => {};

  @State private wheelOffset: number = 0;
  @State private lastPulseDir: string = '';
  @State private stepDelta: number = 0;
  private dragAccum: number = 0;
  private slats: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8];

  private triggerStep(direction: string): void {
    this.lastPulseDir = direction;
    this.stepDelta += direction === 'up' ? 1 : -1;
    this.wheelOffset = (this.wheelOffset + (direction === 'up' ? -10 : 10)) % 20;
    this.onStep(direction, 120);
  }

  private readoutText(): string {
    if (this.displayLimit.length > 0) {
      return this.displayLimit;
    }
    if (this.stepDelta > 0) {
      return `+${this.stepDelta}`;
    }
    return `${this.stepDelta}`;
  }

  build() {
    Column({ space: 3 }) {
      // Live limiter speed / step readout (always visible while scrolling!)
      Column({ space: 1 }) {
        Text(this.displayLimit.length > 0 ? 'LIM M/S' : 'LIM STEP')
          .fontSize(this.slim ? 8 : 9)
          .fontWeight(FontWeight.Bold)
          .fontColor('#5B8FA6')
        Text(this.readoutText())
          .fontSize(this.slim ? 14 : 17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.lastPulseDir === 'up' ? '#5CD9A2' : (this.lastPulseDir === 'down' ? '#F0AD4E' : (this.limiterActive ? '#E6FAFF' : '#7D9FB0')))
          .maxLines(1)
      }
      .width('100%')
      .padding({ top: 4, bottom: 4, left: 2, right: 2 })
      .backgroundColor('#03080D')
      .border({ width: { top: 2, left: 1, right: 1, bottom: 1 }, color: this.limiterActive ? this.accent : '#1F4156' })
      .alignItems(HorizontalAlign.Center)

      Button(this.slim ? '▲' : '▲ +')
        .width('100%')
        .height(this.slim ? 26 : 32)
        .fontSize(this.slim ? 11 : 12)
        .fontWeight(FontWeight.Bold)
        .fontColor('#E6FAFF')
        .backgroundColor('#0E2534')
        .borderRadius(0)
        .border({ width: 1, color: this.limiterActive ? this.accent : '#21445A' })
        .onClick(() => {
          this.triggerStep('up');
        })

      // Ribbed vertical tactile thumb-scroll wheel
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 6 }) {
          ForEach(this.slats, (idx: number) => {
            Row()
              .width(this.slim ? '72%' : '78%')
              .height(idx === 4 ? 4 : 3)
              .backgroundColor(
                idx === 4
                  ? (this.limiterActive ? this.accent : '#5D859B')
                  : (Math.abs(idx - 4) <= 2 ? '#2B536A' : '#183040')
              )
          }, (idx: number) => `slat-${idx}-${this.limiterActive ? 1 : 0}-${this.slim ? 1 : 0}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .translate({ x: 0, y: this.wheelOffset })
        .animation({ duration: 90, curve: Curve.EaseOut })

        Row()
          .width('100%')
          .height(2)
          .backgroundColor(this.limiterActive ? this.accent : '#3C6278')
          .opacity(0.65)
      }
      .layoutWeight(1)
      .width('100%')
      .clip(true)
      .backgroundColor('#03090F')
      .border({
        width: { top: 2, bottom: 2, left: 1.5, right: 1.5 },
        color: this.limiterActive ? this.accent : '#1F4156'
      })
      .gesture(
        PanGesture({ direction: PanDirection.Vertical, distance: 4 })
          .onActionStart(() => {
            this.dragAccum = 0;
          })
          .onActionUpdate((event: GestureEvent) => {
            const delta: number = event.offsetY - this.dragAccum;
            if (Math.abs(delta) >= 20) {
              if (delta < 0) {
                this.triggerStep('up');
              } else {
                this.triggerStep('down');
              }
              this.dragAccum = event.offsetY;
            }
          })
          .onActionEnd(() => {
            this.dragAccum = 0;
            this.wheelOffset = 0;
          })
      )

      Button(this.slim ? '▼' : '▼ −')
        .width('100%')
        .height(this.slim ? 26 : 32)
        .fontSize(this.slim ? 11 : 12)
        .fontWeight(FontWeight.Bold)
        .fontColor('#E6FAFF')
        .backgroundColor('#0E2534')
        .borderRadius(0)
        .border({ width: 1, color: this.limiterActive ? this.accent : '#21445A' })
        .onClick(() => {
          this.triggerStep('down');
        })

      if (!this.slim) {
        Text(this.lastPulseDir === 'up' ? 'SPEED UP ▲' : (this.lastPulseDir === 'down' ? 'SPEED DN ▼' : '上下拖动滚轮'))
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.limiterActive ? this.accent : '#658CA1')
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }
}

interface ModeEntry {
  code: string;
  label: string;
  opKey: string;
  actionId: string;
  accent: string;
}

const OPERATOR_MODES: ModeEntry[] = [
  { code: 'FLT', label: '飞行', opKey: 'FLIGHT', actionId: 'set_mode_flight', accent: '#2DC4E4' },
  { code: 'GUN', label: '战斗', opKey: 'COMBAT', actionId: 'set_mode_guns', accent: '#DF3E47' },
  { code: 'QTM', label: '量子', opKey: 'QT_NAV', actionId: 'set_mode_quantum', accent: '#33C784' },
  { code: 'SCN', label: '扫描', opKey: 'SCANNING', actionId: 'set_mode_scan', accent: '#38AEE8' },
  { code: 'MIN', label: '采矿', opKey: 'MINING', actionId: 'set_mode_mining', accent: '#FF9429' },
  { code: 'SLV', label: '打捞', opKey: 'SALVAGE', actionId: 'set_mode_salvage', accent: '#FF9429' },
  { code: 'RFL', label: '加油', opKey: 'REFUEL', actionId: 'set_mode_refuel', accent: '#E89A2C' }
];

@Component
export struct OperatorModeDial {
  @Prop currentMode: string = 'FLIGHT';
  @Prop compact: boolean = false;
  onSelectMode: (actionId: string) => void = (_actionId: string) => {};

  build() {
    Row({ space: 4 }) {
      ForEach(OPERATOR_MODES, (item: ModeEntry) => {
        Row({ space: this.compact ? 0 : 4 }) {
          Row()
            .width(3)
            .height('60%')
            .backgroundColor(this.currentMode === item.opKey ? item.accent : '#1A2B36')
          Text(item.code)
            .fontSize(this.compact ? 10 : 11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.currentMode === item.opKey ? '#FFFFFF' : '#7D9FB0')
          if (!this.compact) {
            Text(item.label)
              .fontSize(9.5)
              .fontColor(this.currentMode === item.opKey ? item.accent : '#567585')
          }
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor(this.currentMode === item.opKey ? '#112A3A' : '#050C13')
        .border({
          width: 1,
          color: this.currentMode === item.opKey ? item.accent : '#1A3547'
        })
        .onClick(() => {
          this.onSelectMode(item.actionId);
        })
      }, (item: ModeEntry) => `${item.code}-${this.currentMode === item.opKey ? 1 : 0}-${this.compact ? 1 : 0}`)
    }
    .width('100%')
    .height('100%')
  }
}
