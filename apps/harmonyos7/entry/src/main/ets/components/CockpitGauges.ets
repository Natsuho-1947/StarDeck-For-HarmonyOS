@Component
export struct SegmentedHudBar {
  @Prop percent: number = 0;
  @Prop segments: number = 10;
  @Prop barColor: string = '#2DC4E4';
  @Prop barHeight: number = 6;

  private indices(): number[] {
    const out: number[] = [];
    for (let i = 0; i < this.segments; i++) {
      out.push(i);
    }
    return out;
  }

  private filledCount(): number {
    const clamped: number = Math.max(0, Math.min(100, this.percent));
    return Math.round((clamped / 100) * this.segments);
  }

  build() {
    Row({ space: 2 }) {
      ForEach(this.indices(), (idx: number) => {
        Row()
          .layoutWeight(1)
          .height(this.barHeight)
          .backgroundColor(idx < this.filledCount() ? this.barColor : '#122434')
      }, (idx: number) => `seg-${this.segments}-${idx}-${idx < this.filledCount() ? 1 : 0}-${this.barColor}`)
    }
    .width('100%')
  }
}

@Component
export struct SpeedArcGauge {
  @Prop @Watch('redraw') speedMps: number = 0;
  @Prop @Watch('redraw') scmMps: number = 230;
  @Prop @Watch('redraw') isNav: boolean = false;
  @Prop @Watch('redraw') isQt: boolean = false;
  @Prop gaugeSize: number = 104;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const cx: number = w / 2;
    const cy: number = h / 2;
    const r: number = Math.min(w, h) * 0.34;
    const startRad: number = (135 * Math.PI) / 180;
    const sweepRad: number = (270 * Math.PI) / 180;

    // 19 precision outer aviation tick marks
    for (let i = 0; i <= 18; i++) {
      const a: number = startRad + (sweepRad * i) / 18;
      const major: boolean = i % 3 === 0;
      const r1: number = r + (major ? 7 : 8);
      const r2: number = r + (major ? 14 : 11);
      this.ctx.beginPath();
      this.ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
      this.ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2);
      this.ctx.strokeStyle = major ? 'rgba(45,196,228,0.68)' : 'rgba(45,196,228,0.28)';
      this.ctx.lineWidth = major ? 1.5 : 1;
      this.ctx.stroke();
    }

    // Track arc
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, startRad, startRad + sweepRad, false);
    this.ctx.strokeStyle = 'rgba(45,196,228,0.16)';
    this.ctx.lineWidth = Math.max(6, Math.round(w * 0.055));
    this.ctx.lineCap = 'butt';
    this.ctx.stroke();

    // Active arc
    const maxRef: number = this.isQt ? 220000 : (this.isNav ? 1200 : Math.max(100, this.scmMps * 1.4));
    const ratio: number = Math.max(0, Math.min(1, this.speedMps / maxRef));
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, startRad, startRad + sweepRad * ratio, false);
    this.ctx.strokeStyle = this.isNav ? '#33C784' : '#2DC4E4';
    this.ctx.lineWidth = Math.max(6, Math.round(w * 0.055));
    this.ctx.stroke();

    // Center readout in exact same coordinate space
    const label: string = this.isQt ? '0.2c' : `${Math.round(this.speedMps)}`;
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillStyle = '#D8F5FC';
    this.ctx.font = `bold ${Math.round(w * 0.23)}px monospace`;
    this.ctx.fillText(label, cx, cy - 2);

    this.ctx.fillStyle = '#5D92A6';
    this.ctx.font = `bold ${Math.max(10, Math.round(w * 0.09))}px monospace`;
    this.ctx.fillText(this.isQt ? 'QUANTUM' : 'VEL M/S', cx, cy + w * 0.15);

    this.ctx.fillStyle = '#528096';
    this.ctx.font = `bold ${Math.max(9, Math.round(w * 0.08))}px monospace`;
    this.ctx.fillText(`SCM ${Math.round(this.scmMps)}`, cx, cy + r + 9);
  }

  build() {
    Canvas(this.ctx)
      .width(this.gaugeSize)
      .height(this.gaugeSize)
      .onReady(() => {
        this.ready = true;
        this.redraw();
      })
      .onAreaChange(() => {
        this.redraw();
      })
  }
}

@Component
export struct ShieldWireframeGauge {
  @Prop @Watch('redraw') facesPct: number[] = [94, 89, 78, 92];
  @Prop @Watch('redraw') hitFlash: boolean = false;
  @Prop gaugeSize: number = 90;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;

  private faceColor(pct: number): string {
    if (this.hitFlash || pct < 35) {
      return '#DF3E47';
    }
    if (pct < 65) {
      return '#E89A2C';
    }
    return '#2DC4E4';
  }

  private drawArcDeg(cx: number, cy: number, r: number, startDeg: number, endDeg: number, col: string): void {
    const s: number = ((startDeg - 90) * Math.PI) / 180;
    const e: number = ((endDeg - 90) * Math.PI) / 180;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, s, e, false);
    this.ctx.strokeStyle = col;
    this.ctx.lineWidth = Math.max(5, Math.round(cx * 0.095));
    this.ctx.stroke();
  }

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const cx: number = w / 2;
    const cy: number = h / 2;
    const r: number = Math.min(w, h) * 0.37;

    // Outer track ring
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, 0, Math.PI * 2);
    this.ctx.strokeStyle = 'rgba(45,196,228,0.14)';
    this.ctx.lineWidth = Math.max(5, Math.round(w * 0.048));
    this.ctx.stroke();

    // Adaptive shield faces: 1 (bubble), 2 (front/back), 4 (quadrant)
    if (this.facesPct.length === 1) {
      this.drawArcDeg(cx, cy, r, 0, 359.5, this.faceColor(this.facesPct[0]));
    } else if (this.facesPct.length === 2) {
      this.drawArcDeg(cx, cy, r, -80, 80, this.faceColor(this.facesPct[0]));
      this.drawArcDeg(cx, cy, r, 100, 260, this.faceColor(this.facesPct[1]));
    } else if (this.facesPct.length >= 4) {
      this.drawArcDeg(cx, cy, r, -36, 36, this.faceColor(this.facesPct[0]));
      this.drawArcDeg(cx, cy, r, 144, 216, this.faceColor(this.facesPct[1]));
      this.drawArcDeg(cx, cy, r, 234, 306, this.faceColor(this.facesPct[2]));
      this.drawArcDeg(cx, cy, r, 54, 126, this.faceColor(this.facesPct[3]));
    }

    // Swept fighter wireframe silhouette
    const s: number = w / 108;
    this.ctx.beginPath();
    this.ctx.moveTo(cx, 26 * s);
    this.ctx.lineTo(59 * s, 39 * s);
    this.ctx.lineTo(76 * s, 58 * s);
    this.ctx.lineTo(73 * s, 63 * s);
    this.ctx.lineTo(59 * s, 57 * s);
    this.ctx.lineTo(57 * s, 72 * s);
    this.ctx.lineTo(63 * s, 77 * s);
    this.ctx.lineTo(cx, 74 * s);
    this.ctx.lineTo(45 * s, 77 * s);
    this.ctx.lineTo(51 * s, 72 * s);
    this.ctx.lineTo(49 * s, 57 * s);
    this.ctx.lineTo(35 * s, 63 * s);
    this.ctx.lineTo(32 * s, 58 * s);
    this.ctx.lineTo(49 * s, 39 * s);
    this.ctx.closePath();
    this.ctx.fillStyle = 'rgba(45,196,228,0.14)';
    this.ctx.fill();
    this.ctx.strokeStyle = 'rgba(120,218,240,0.82)';
    this.ctx.lineWidth = 1.2;
    this.ctx.stroke();

    // F / A / P / S quadrant labels
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillStyle = '#7BD0E3';
    this.ctx.font = `bold ${Math.max(9, Math.round(w * 0.09))}px monospace`;
    const fVal: number = this.facesPct.length > 0 ? Math.round(this.facesPct[0]) : 0;
    const aVal: number = this.facesPct.length > 1 ? Math.round(this.facesPct[1]) : fVal;
    this.ctx.fillText(`F ${fVal}`, cx, 8 * s);
    this.ctx.fillText(`A ${aVal}`, cx, 100 * s);
    if (this.facesPct.length >= 4) {
      this.ctx.font = `bold ${Math.max(8, Math.round(w * 0.078))}px monospace`;
      this.ctx.fillText(`${Math.round(this.facesPct[2])}`, 8 * s, cy);
      this.ctx.fillText(`${Math.round(this.facesPct[3])}`, 100 * s, cy);
    }
  }

  build() {
    Canvas(this.ctx)
      .width(this.gaugeSize)
      .height(this.gaugeSize)
      .onReady(() => {
        this.ready = true;
        this.redraw();
      })
      .onAreaChange(() => {
        this.redraw();
      })
  }
}
