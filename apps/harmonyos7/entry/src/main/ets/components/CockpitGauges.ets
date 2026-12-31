import { triggerHapticTick } from '../utils/Haptics';

@Component
export struct CompassTapeGauge {
  @Prop @Watch('redraw') headingDeg: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private cw: number = 0;
  private ch: number = 0;

  private normDeg(deg: number): number {
    const safe: number = Number.isFinite(deg) ? deg : 0;
    const mod: number = safe % 360;
    return mod < 0 ? mod + 360 : mod;
  }

  private formatTickLabel(deg: number): string {
    if (deg === 0) return 'N';
    if (deg === 45) return 'NE';
    if (deg === 90) return 'E';
    if (deg === 135) return 'SE';
    if (deg === 180) return 'S';
    if (deg === 225) return 'SW';
    if (deg === 270) return 'W';
    if (deg === 315) return 'NW';
    if (deg < 10) return `00${deg}`;
    if (deg < 100) return `0${deg}`;
    return `${deg}`;
  }

  private formatHeading(hdg: number): string {
    const rounded: number = Math.round(hdg) % 360;
    if (rounded < 10) return `00${rounded}°`;
    if (rounded < 100) return `0${rounded}°`;
    return `${rounded}°`;
  }

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const w: number = this.cw > 0 ? this.cw : this.ctx.width;
    const h: number = this.ch > 0 ? this.ch : this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }

    const hdg: number = this.normDeg(this.headingDeg);
    const cx: number = w / 2;
    const rulerTop: number = 1;
    const rulerBottom: number = Math.round(h * 0.54);
    const spanDeg: number = 84; // ±42° visible window for crisp, large arm's-length labels
    const pxPerDeg: number = w / spanDeg;

    this.ctx.clearRect(0, 0, w, h);

    // Subtle ruler backdrop band
    this.ctx.fillStyle = '#02070C';
    this.ctx.fillRect(0, rulerTop, w, rulerBottom - rulerTop);

    // Top & bottom crisp micro hairlines
    this.ctx.strokeStyle = 'rgba(45,196,228,0.34)';
    this.ctx.lineWidth = 1;
    this.ctx.beginPath();
    this.ctx.moveTo(0, rulerTop);
    this.ctx.lineTo(w, rulerTop);
    this.ctx.moveTo(0, rulerBottom);
    this.ctx.lineTo(w, rulerBottom);
    this.ctx.stroke();

    // Smoothly scrolling compass ticks every 5° (seamless 0° <-> 359° wrap)
    const minTick: number = Math.floor((hdg - spanDeg / 2) / 5) * 5;
    const maxTick: number = Math.ceil((hdg + spanDeg / 2) / 5) * 5;
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'top';

    for (let raw: number = minTick; raw <= maxTick; raw += 5) {
      const x: number = cx + (raw - hdg) * pxPerDeg;
      if (x < -24 || x > w + 24) {
        continue;
      }
      const distRatio: number = Math.min(1, Math.abs(x - cx) / (w / 2));
      const fade: number = Math.max(0.10, 1 - Math.pow(distRatio, 1.8));
      const deg: number = this.normDeg(raw);
      const isCardinal: boolean = deg % 90 === 0;
      const isIntercardinal: boolean = deg % 45 === 0 && !isCardinal;
      const isMajor30: boolean = deg % 30 === 0 && !isCardinal;
      const isTen: boolean = deg % 10 === 0;

      const tickH: number = isCardinal ? 9 : (isMajor30 || isIntercardinal ? 7 : (isTen ? 5 : 3));
      this.ctx.globalAlpha = fade;
      this.ctx.strokeStyle = isCardinal ? '#7CE5F7' : (isMajor30 || isIntercardinal ? '#2DC4E4' : '#4C7B91');
      this.ctx.lineWidth = isCardinal ? 2.0 : 1.1;
      this.ctx.beginPath();
      this.ctx.moveTo(x, rulerBottom);
      this.ctx.lineTo(x, rulerBottom - tickH);
      this.ctx.stroke();

      if (isCardinal || isMajor30 || isIntercardinal) {
        this.ctx.fillStyle = isCardinal ? '#E6FAFF' : (isIntercardinal ? '#9BE0F0' : '#85BFD4');
        this.ctx.font = `bold ${isCardinal ? 16 : 13}vp monospace`;
        this.ctx.fillText(this.formatTickLabel(deg), x, rulerTop + 2);
      }
    }

    this.ctx.globalAlpha = 1;

    // Subtle center index tick inside ruler
    this.ctx.strokeStyle = '#2DC4E4';
    this.ctx.lineWidth = 2;
    this.ctx.beginPath();
    this.ctx.moveTo(cx, rulerBottom - 9);
    this.ctx.lineTo(cx, rulerBottom + 1);
    this.ctx.stroke();

    // Upward pointer caret (▲) directly beneath center mark
    const arrowTipY: number = rulerBottom + 1;
    const arrowBaseY: number = arrowTipY + 5;
    this.ctx.fillStyle = '#2DC4E4';
    this.ctx.beginPath();
    this.ctx.moveTo(cx, arrowTipY);
    this.ctx.lineTo(cx - 6, arrowBaseY);
    this.ctx.lineTo(cx + 6, arrowBaseY);
    this.ctx.closePath();
    this.ctx.fill();

    // Live boxed heading readout directly below arrow (kept at crisp 16vp bold)
    const boxW: number = 78;
    const boxH: number = Math.max(20, h - arrowBaseY - 2);
    const boxX: number = cx - boxW / 2;
    const boxY: number = arrowBaseY + 1;
    this.ctx.fillStyle = '#071B27';
    this.ctx.fillRect(boxX, boxY, boxW, boxH);
    this.ctx.strokeStyle = '#2DC4E4';
    this.ctx.lineWidth = 1.4;
    this.ctx.strokeRect(boxX, boxY, boxW, boxH);

    this.ctx.fillStyle = '#E6FAFF';
    this.ctx.font = 'bold 16vp monospace';
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillText(this.formatHeading(hdg), cx, boxY + boxH / 2 + 0.5);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.ready = true;
        this.cw = this.ctx.width;
        this.ch = this.ctx.height;
        this.redraw();
      })
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        this.cw = Number(newVal.width);
        this.ch = Number(newVal.height);
        this.redraw();
      })
  }
}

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
  @Prop @Watch('redraw') bigNumberOnly: boolean = false;
  onToggleMode: () => void = () => {};

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private cw: number = 0;
  private ch: number = 0;

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const w: number = this.cw > 0 ? this.cw : this.ctx.width;
    const h: number = this.ch > 0 ? this.ch : this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const cx: number = w / 2;
    const cy: number = h / 2;
    const label: string = this.isQt ? '0.2c' : `${Math.round(this.speedMps)}`;

    // Minimal giant-number mode (tap anywhere on the gauge to toggle)
    if (this.bigNumberOnly) {
      const widthFit: number = (w * 0.90) / Math.max(1.6, label.length * 0.62);
      const heightFit: number = h * 0.62;
      const bigPx: number = Math.max(24, Math.min(Math.round(heightFit), Math.round(widthFit)));
      this.ctx.textAlign = 'center';
      this.ctx.textBaseline = 'middle';
      this.ctx.fillStyle = this.isQt ? '#2DC4E4' : (this.isNav ? '#6CE3AA' : '#E0F7FC');
      this.ctx.font = `bold ${bigPx}px monospace`;
      this.ctx.fillText(label, cx, cy);
      return;
    }

    const d: number = Math.min(w, h);
    const r: number = d * 0.36;
    const startRad: number = (135 * Math.PI) / 180;
    const sweepRad: number = (270 * Math.PI) / 180;
    const trackWidth: number = Math.max(6, Math.round(d * 0.06));

    // 19 precision outer aviation tick marks
    for (let i = 0; i <= 18; i++) {
      const a: number = startRad + (sweepRad * i) / 18;
      const major: boolean = i % 3 === 0;
      const r1: number = r + d * 0.055;
      const r2: number = r + d * (major ? 0.115 : 0.088);
      this.ctx.beginPath();
      this.ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
      this.ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2);
      this.ctx.strokeStyle = major ? 'rgba(45,196,228,0.72)' : 'rgba(45,196,228,0.30)';
      this.ctx.lineWidth = major ? Math.max(1.5, d * 0.01) : 1;
      this.ctx.stroke();
    }

    // Track arc
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, startRad, startRad + sweepRad, false);
    this.ctx.strokeStyle = 'rgba(45,196,228,0.16)';
    this.ctx.lineWidth = trackWidth;
    this.ctx.lineCap = 'butt';
    this.ctx.stroke();

    // Active arc (guard against ArkUI Canvas drawing a full 360° circle when startAngle === endAngle)
    const maxRef: number = this.isQt ? 220000 : (this.isNav ? 1200 : Math.max(100, this.scmMps * 1.4));
    const safeSpeed: number = Number.isFinite(this.speedMps) ? Math.max(0, this.speedMps) : 0;
    const ratio: number = Math.max(0, Math.min(1, safeSpeed / maxRef));
    if (ratio > 0.002) {
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, r, startRad, startRad + sweepRad * ratio, false);
      this.ctx.strokeStyle = this.isNav ? '#33C784' : '#2DC4E4';
      this.ctx.lineWidth = trackWidth;
      this.ctx.stroke();
    }

    // Inner subtle dashed ring
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r * 0.78, 0, Math.PI * 2);
    this.ctx.strokeStyle = 'rgba(45,196,228,0.14)';
    this.ctx.lineWidth = 1;
    this.ctx.stroke();

    // Center readout in exact same coordinate space
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillStyle = '#E0F7FC';
    this.ctx.font = `bold ${Math.round(d * 0.24)}px monospace`;
    this.ctx.fillText(label, cx, cy - d * 0.02);

    this.ctx.fillStyle = '#6FA7BA';
    this.ctx.font = `bold ${Math.max(10, Math.round(d * 0.088))}px monospace`;
    this.ctx.fillText(this.isQt ? 'QUANTUM' : 'VEL M/S', cx, cy + d * 0.14);

    this.ctx.fillStyle = '#5D92A6';
    this.ctx.font = `bold ${Math.max(10, Math.round(d * 0.075))}px monospace`;
    this.ctx.fillText(`SCM ${Math.round(this.scmMps)}`, cx, cy + r + d * 0.07);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.ready = true;
        this.cw = this.ctx.width;
        this.ch = this.ctx.height;
        this.redraw();
      })
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        this.cw = Number(newVal.width);
        this.ch = Number(newVal.height);
        this.redraw();
      })
      .onClick(() => {
        triggerHapticTick(12);
        this.onToggleMode();
      })
  }
}

@Component
export struct ShieldWireframeGauge {
  @Prop @Watch('redraw') facesPct: number[] = [94, 89, 78, 92];
  @Prop @Watch('redraw') hitFlash: boolean = false;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private cw: number = 0;
  private ch: number = 0;

  private faceColor(pct: number): string {
    if (this.hitFlash || pct < 35) {
      return '#DF3E47';
    }
    if (pct < 65) {
      return '#E89A2C';
    }
    return '#2DC4E4';
  }

  private drawArcDeg(cx: number, cy: number, r: number, startDeg: number, endDeg: number, col: string, lw: number): void {
    if (endDeg - startDeg <= 0.01) {
      return;
    }
    const s: number = ((startDeg - 90) * Math.PI) / 180;
    const e: number = ((endDeg - 90) * Math.PI) / 180;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, s, e, false);
    this.ctx.strokeStyle = col;
    this.ctx.lineWidth = lw;
    this.ctx.stroke();
  }

  private drawFaceArc(cx: number, cy: number, r: number, startDeg: number, endDeg: number, pct: number, lw: number): void {
    const safePct: number = Number.isFinite(pct) ? Math.max(0, Math.min(100, pct)) : 0;
    const span: number = endDeg - startDeg;
    const center: number = (startDeg + endDeg) / 2;
    const fillHalf: number = (span * (safePct / 100)) / 2;
    // Dim slot track showing 100% capacity
    this.drawArcDeg(cx, cy, r, startDeg, endDeg, 'rgba(45,196,228,0.16)', lw);
    // Live proportional bar centered within the face slot
    if (fillHalf > 0.25) {
      this.drawArcDeg(cx, cy, r, center - fillHalf, center + fillHalf, this.faceColor(safePct), lw);
    }
  }

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const w: number = this.cw > 0 ? this.cw : this.ctx.width;
    const h: number = this.ch > 0 ? this.ch : this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const cx: number = w / 2;
    const cy: number = h / 2;
    const d: number = Math.min(w, h);
    const lw: number = Math.max(6, Math.round(d * 0.056));
    // Maximize ring size while reserving exact vp room for 14vp "100" (sides) & 15vp "F 100" (top/bottom)
    const maxRByW: number = w / 2 - 34 - lw / 2;
    const maxRByH: number = h / 2 - 22 - lw / 2;
    const r: number = Math.max(26, Math.min(maxRByW, maxRByH));
    const outerR: number = r + lw / 2;

    // Outer track ring
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, r, 0, Math.PI * 2);
    this.ctx.strokeStyle = 'rgba(45,196,228,0.14)';
    this.ctx.lineWidth = lw;
    this.ctx.stroke();

    // Adaptive proportional shield faces: 1 (bubble), 2 (front/back), 4 (quadrant)
    if (this.facesPct.length === 1) {
      this.drawFaceArc(cx, cy, r, -179.5, 179.5, this.facesPct[0], lw);
    } else if (this.facesPct.length === 2) {
      this.drawFaceArc(cx, cy, r, -80, 80, this.facesPct[0], lw);
      this.drawFaceArc(cx, cy, r, 100, 260, this.facesPct[1], lw);
    } else if (this.facesPct.length >= 4) {
      this.drawFaceArc(cx, cy, r, -36, 36, this.facesPct[0], lw);
      this.drawFaceArc(cx, cy, r, 144, 216, this.facesPct[1], lw);
      this.drawFaceArc(cx, cy, r, 234, 306, this.facesPct[2], lw);
      this.drawFaceArc(cx, cy, r, 54, 126, this.facesPct[3], lw);
    }

    // Swept fighter wireframe silhouette centered inside ring (scales proportionally to inner ring)
    const s: number = Math.max(0.45, (r - lw * 0.5) / 31);
    const ox: number = cx - 54 * s;
    const oy: number = cy - 54 * s;
    this.ctx.beginPath();
    this.ctx.moveTo(ox + 54 * s, oy + 26 * s);
    this.ctx.lineTo(ox + 59 * s, oy + 39 * s);
    this.ctx.lineTo(ox + 76 * s, oy + 58 * s);
    this.ctx.lineTo(ox + 73 * s, oy + 63 * s);
    this.ctx.lineTo(ox + 59 * s, oy + 57 * s);
    this.ctx.lineTo(ox + 57 * s, oy + 72 * s);
    this.ctx.lineTo(ox + 63 * s, oy + 77 * s);
    this.ctx.lineTo(ox + 54 * s, oy + 74 * s);
    this.ctx.lineTo(ox + 45 * s, oy + 77 * s);
    this.ctx.lineTo(ox + 51 * s, oy + 72 * s);
    this.ctx.lineTo(ox + 49 * s, oy + 57 * s);
    this.ctx.lineTo(ox + 35 * s, oy + 63 * s);
    this.ctx.lineTo(ox + 32 * s, oy + 58 * s);
    this.ctx.lineTo(ox + 49 * s, oy + 39 * s);
    this.ctx.closePath();
    this.ctx.fillStyle = this.hitFlash ? 'rgba(223,62,71,0.22)' : 'rgba(45,196,228,0.16)';
    this.ctx.fill();
    this.ctx.strokeStyle = this.hitFlash ? '#FF6B73' : 'rgba(130,224,244,0.90)';
    this.ctx.lineWidth = Math.max(1.2, s * 1.1);
    this.ctx.stroke();

    // F / A / P / S quadrant labels in crisp vp units matching FlightCard & CompassTapeGauge
    this.ctx.textAlign = 'center';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillStyle = '#8AD8E8';
    this.ctx.font = 'bold 15vp monospace';
    const fVal: number = this.facesPct.length > 0 ? Math.round(this.facesPct[0]) : 0;
    const aVal: number = this.facesPct.length > 1 ? Math.round(this.facesPct[1]) : fVal;
    const vGap: number = 11;
    this.ctx.fillText(`F ${fVal}`, cx, Math.max(10, cy - outerR - vGap));
    this.ctx.fillText(`A ${aVal}`, cx, Math.min(h - 10, cy + outerR + vGap));
    if (this.facesPct.length >= 4) {
      const sideGap: number = 5;
      this.ctx.font = 'bold 14vp monospace';
      this.ctx.textAlign = 'right';
      this.ctx.fillText(`${Math.round(this.facesPct[2])}`, cx - outerR - sideGap, cy);
      this.ctx.textAlign = 'left';
      this.ctx.fillText(`${Math.round(this.facesPct[3])}`, cx + outerR + sideGap, cy);
      this.ctx.textAlign = 'center';
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.ready = true;
        this.cw = this.ctx.width;
        this.ch = this.ctx.height;
        this.redraw();
      })
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        this.cw = Number(newVal.width);
        this.ch = Number(newVal.height);
        this.redraw();
      })
  }
}
