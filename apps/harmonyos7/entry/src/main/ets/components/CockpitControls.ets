import { triggerHapticTick } from '../utils/Haptics';

@Component
export struct SpeedLimiterWheel {
  @Prop @Watch('redraw') limiterActive: boolean = false;
  @Prop @Watch('redraw') accent: string = '#2DC4E4';
  @Prop slim: boolean = false;
  onStep: (direction: string, holdMs: number) => void = (_direction: string, _holdMs: number) => {};

  @State private pulseDir: string = ''; // '' | 'up' | 'down'
  @State private pulseBoost: boolean = false;
  private wheelPhase: number = 0;
  private lastDragY: number = 0;
  private lastDragMs: number = 0;
  private lastSendMs: number = 0;
  private smoothSpeedVpS: number = 0;
  private stepAccum: number = 0;
  private pendingSteps: number = 0;
  private pendingDir: string = '';
  private pulseTimer: number = -1;
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private canvasW: number = 0;
  private canvasH: number = 0;

  private readonly pitchVp: number = 9;
  private readonly stepVp: number = 10;
  private readonly clickHoldMs: number = 220;
  private readonly dragBaseHoldMs: number = 110;
  private readonly dragMinGapMs: number = 90;
  private readonly maxHoldMs: number = 2600;

  aboutToDisappear(): void {
    if (this.pulseTimer !== -1) {
      clearTimeout(this.pulseTimer);
      this.pulseTimer = -1;
    }
  }

  private flashDirection(direction: string, boosted: boolean): void {
    this.pulseDir = direction;
    this.pulseBoost = boosted;
    if (this.pulseTimer !== -1) {
      clearTimeout(this.pulseTimer);
    }
    this.pulseTimer = setTimeout(() => {
      this.pulseDir = '';
      this.pulseBoost = false;
      this.pulseTimer = -1;
    }, boosted ? 220 : 160);
  }

  private triggerStep(direction: string, advanceWheel: boolean, holdMs: number, boosted: boolean): void {
    if (advanceWheel) {
      // Advance continuously without resetting or rebounding
      this.wheelPhase += direction === 'up' ? -this.pitchVp : this.pitchVp;
      this.redraw();
    }
    this.flashDirection(direction, boosted);
    triggerHapticTick(10);
    this.onStep(direction, Math.max(70, Math.min(this.maxHoldMs, Math.round(holdMs))));
  }

  private flushPendingDrag(force: boolean): void {
    if (this.pendingSteps <= 0 || this.pendingDir.length === 0) {
      return;
    }
    const nowMs: number = Date.now();
    // Strictly monotonic speed scaling: slow drag = fine steps (1.0x), fast flick = bigger burst (1.6x / 2.4x)
    const speed: number = this.smoothSpeedVpS;
    const speedMult: number = speed >= 500 ? 2.4 : (speed >= 220 ? 1.6 : 1.0);
    const boosted: boolean = speed >= 220;
    if (!force && (nowMs - this.lastSendMs) < this.dragMinGapMs) {
      return;
    }
    // Scale with ALL accumulated pendingSteps so fast flicks NEVER lose distance to throttling/capping
    const combinedHoldMs: number = Math.min(
      this.maxHoldMs,
      Math.round(this.dragBaseHoldMs * speedMult * this.pendingSteps)
    );
    const dir: string = this.pendingDir;
    this.pendingSteps = 0;
    this.pendingDir = '';
    this.lastSendMs = nowMs;
    this.triggerStep(dir, false, combinedHoldMs, boosted);
  }

  private redraw(): void {
    const w: number = this.canvasW;
    const h: number = this.canvasH;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.ctx;
    ctx.clearRect(0, 0, w, h);

    // Recessed drum background
    ctx.fillStyle = '#03080E';
    ctx.fillRect(0, 0, w, h);

    // Top / bottom shadow vignette so ridges appear to wrap around a cylinder
    const midY: number = h / 2;
    const radius: number = Math.max(h * 0.56, 40);
    const wrappedOffset: number = ((this.wheelPhase % this.pitchVp) + this.pitchVp) % this.pitchVp;

    // Draw continuous horizontal drum ridges
    for (let y = wrappedOffset - this.pitchVp; y <= h + this.pitchVp; y += this.pitchVp) {
      const distNorm: number = Math.abs(y - midY) / radius;
      if (distNorm >= 1.0) {
        continue;
      }
      const depth: number = Math.cos(distNorm * (Math.PI / 2)); // 1 at center, 0 at edges
      const ridgeW: number = w * (0.48 + 0.34 * depth);
      const ridgeX: number = (w - ridgeW) / 2;
      const ridgeH: number = 1.2 + 2.0 * depth;

      // Subtle dark slot shadow just below each ridge
      ctx.fillStyle = `rgba(0, 0, 0, ${(0.55 * depth).toFixed(2)})`;
      ctx.fillRect(ridgeX, y + ridgeH * 0.5, ridgeW, 1.3);

      // Metallic ridge face (accent highlight near center when active)
      if (this.limiterActive && distNorm < 0.24) {
        ctx.fillStyle = this.accent;
      } else if (this.limiterActive) {
        ctx.fillStyle = `rgba(60, 148, 178, ${(0.28 + 0.55 * depth).toFixed(2)})`;
      } else {
        ctx.fillStyle = `rgba(92, 122, 138, ${(0.22 + 0.45 * depth).toFixed(2)})`;
      }
      ctx.fillRect(ridgeX, y - ridgeH * 0.5, ridgeW, ridgeH);

      // Crisp specular edge line on top of each ridge
      ctx.fillStyle = this.limiterActive
        ? `rgba(210, 248, 255, ${(0.18 + 0.42 * depth).toFixed(2)})`
        : `rgba(180, 206, 218, ${(0.10 + 0.26 * depth).toFixed(2)})`;
      ctx.fillRect(ridgeX, y - ridgeH * 0.5, ridgeW, 0.7);
    }

    // Center crosshair indicator ticks on left & right bezel walls
    ctx.fillStyle = this.limiterActive ? this.accent : '#4B6F82';
    ctx.fillRect(0, midY - 1, 6, 2);
    ctx.fillRect(w - 6, midY - 1, 6, 2);

    // Subtle vertical drum edge shadows
    ctx.fillStyle = 'rgba(0, 0, 0, 0.42)';
    ctx.fillRect(0, 0, 4, h);
    ctx.fillRect(w - 4, 0, 4, h);
    ctx.fillRect(0, 0, w, 12);
    ctx.fillRect(0, h - 12, w, 12);
  }

  build() {
    Column({ space: 4 }) {
      // Minimal status label (no misleading speed/step number — API v1 exposes bool only)
      Text('LIM')
        .width('100%')
        .padding({ top: 3, bottom: 3 })
        .fontSize(this.slim ? 10 : 11)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1.2)
        .textAlign(TextAlign.Center)
        .fontColor(this.limiterActive ? this.accent : '#5B8FA6')
        .backgroundColor('#03080D')
        .border({
          width: { top: 2, left: 1, right: 1, bottom: 1 },
          color: this.limiterActive ? this.accent : '#1F4156'
        })

      Button(this.slim ? '▲' : '▲ +')
        .width('100%')
        .height(this.slim ? 28 : 34)
        .fontSize(this.slim ? 11.5 : 12.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.pulseDir === 'up' ? '#041016' : '#E6FAFF')
        .backgroundColor(this.pulseDir === 'up' ? (this.pulseBoost ? '#8DF5C3' : '#5CD9A2') : '#0E2534')
        .borderRadius(0)
        .border({ width: 1, color: this.pulseDir === 'up' ? (this.pulseBoost ? '#C4FCE0' : '#5CD9A2') : (this.limiterActive ? this.accent : '#21445A') })
        .onClick(() => {
          this.triggerStep('up', true, this.clickHoldMs, false);
        })

      // Continuous non-rebounding cylindrical thumb roller
      Canvas(this.ctx)
        .layoutWeight(1)
        .width('100%')
        .border({
          width: { top: 2, bottom: 2, left: 1.5, right: 1.5 },
          color: this.limiterActive ? this.accent : '#1F4156'
        })
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          this.canvasW = Number(newVal.width);
          this.canvasH = Number(newVal.height);
          this.redraw();
        })
        .onReady(() => {
          this.redraw();
        })
        .gesture(
          PanGesture({ direction: PanDirection.Vertical, distance: 2 })
            .onActionStart(() => {
              this.lastDragY = 0;
              this.lastDragMs = Date.now();
              this.smoothSpeedVpS = 0;
              this.stepAccum = 0;
              this.pendingSteps = 0;
              this.pendingDir = '';
            })
            .onActionUpdate((event: GestureEvent) => {
              const nowMs: number = Date.now();
              const dy: number = event.offsetY - this.lastDragY;
              const dtSec: number = Math.max(0.012, (nowMs - this.lastDragMs) / 1000);
              this.lastDragY = event.offsetY;
              this.lastDragMs = nowMs;

              // Smoothed instantaneous drag speed in vp/sec
              const rawSpeed: number = Math.abs(dy) / dtSec;
              this.smoothSpeedVpS = this.smoothSpeedVpS === 0 ? rawSpeed : (this.smoothSpeedVpS * 0.6 + rawSpeed * 0.4);

              // Direct 1:1 roller movement; stays wherever released (no rebound!)
              this.wheelPhase += dy;
              this.stepAccum += dy;
              this.redraw();

              while (Math.abs(this.stepAccum) >= this.stepVp) {
                const dir: string = this.stepAccum < 0 ? 'up' : 'down';
                if (this.stepAccum < 0) {
                  this.stepAccum += this.stepVp;
                } else {
                  this.stepAccum -= this.stepVp;
                }
                if (this.pendingDir.length > 0 && this.pendingDir !== dir) {
                  this.flushPendingDrag(true);
                }
                this.pendingDir = dir;
                this.pendingSteps += 1;
              }
              this.flushPendingDrag(false);
            })
            .onActionEnd(() => {
              this.flushPendingDrag(true);
              this.lastDragY = 0;
              this.stepAccum = 0;
              this.smoothSpeedVpS = 0;
            })
        )

      Button(this.slim ? '▼' : '▼ −')
        .width('100%')
        .height(this.slim ? 28 : 34)
        .fontSize(this.slim ? 11.5 : 12.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.pulseDir === 'down' ? '#160E02' : '#E6FAFF')
        .backgroundColor(this.pulseDir === 'down' ? (this.pulseBoost ? '#FFD166' : '#F0AD4E') : '#0E2534')
        .borderRadius(0)
        .border({ width: 1, color: this.pulseDir === 'down' ? (this.pulseBoost ? '#FFE6A3' : '#F0AD4E') : (this.limiterActive ? this.accent : '#21445A') })
        .onClick(() => {
          this.triggerStep('down', true, this.clickHoldMs, false);
        })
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
            .minFontSize(10)
            .maxFontSize(this.compact ? 10 : 11)
            .maxLines(1)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.currentMode === item.opKey ? '#FFFFFF' : '#7D9FB0')
          if (!this.compact) {
            Text(item.label)
              .fontSize(10)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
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
          triggerHapticTick(15);
          this.onSelectMode(item.actionId);
        })
      }, (item: ModeEntry) => `${item.code}-${this.currentMode === item.opKey ? 1 : 0}-${this.compact ? 1 : 0}`)
    }
    .width('100%')
    .height('100%')
  }
}
