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
    const isCompact: boolean = h < 54;
    const rulerTop: number = 1;
    const rulerBottom: number = Math.round(h * (isCompact ? 0.50 : 0.54));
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

      const tickH: number = isCompact
        ? (isCardinal ? 6 : (isMajor30 || isIntercardinal ? 5 : (isTen ? 3.5 : 2)))
        : (isCardinal ? 9 : (isMajor30 || isIntercardinal ? 7 : (isTen ? 5 : 3)));
      this.ctx.globalAlpha = fade;
      this.ctx.strokeStyle = isCardinal ? '#7CE5F7' : (isMajor30 || isIntercardinal ? '#2DC4E4' : '#4C7B91');
      this.ctx.lineWidth = isCardinal ? 2.0 : 1.1;
      this.ctx.beginPath();
      this.ctx.moveTo(x, rulerBottom);
      this.ctx.lineTo(x, rulerBottom - tickH);
      this.ctx.stroke();

      if (isCardinal || isMajor30 || isIntercardinal) {
        this.ctx.fillStyle = isCardinal ? '#E6FAFF' : (isIntercardinal ? '#9BE0F0' : '#85BFD4');
        const lblSize: number = isCompact ? (isCardinal ? 12 : 10.5) : (isCardinal ? 16 : 13);
        this.ctx.font = `bold ${lblSize}vp monospace`;
        this.ctx.fillText(this.formatTickLabel(deg), x, rulerTop + (isCompact ? 1.5 : 2));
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
    const arrowBaseY: number = arrowTipY + (isCompact ? 4 : 5);
    this.ctx.fillStyle = '#2DC4E4';
    this.ctx.beginPath();
    this.ctx.moveTo(cx, arrowTipY);
    this.ctx.lineTo(cx - (isCompact ? 5 : 6), arrowBaseY);
    this.ctx.lineTo(cx + (isCompact ? 5 : 6), arrowBaseY);
    this.ctx.closePath();
    this.ctx.fill();

    // Live boxed heading readout directly below arrow (always fits strictly inside canvas height)
    const boxW: number = isCompact ? 68 : 78;
    const boxY: number = arrowBaseY + 1;
    const boxH: number = Math.max(12, h - boxY - 1);
    const boxX: number = cx - boxW / 2;
    this.ctx.fillStyle = '#071B27';
    this.ctx.fillRect(boxX, boxY, boxW, boxH);
    this.ctx.strokeStyle = '#2DC4E4';
    this.ctx.lineWidth = isCompact ? 1.2 : 1.4;
    this.ctx.strokeRect(boxX, boxY, boxW, boxH);

    this.ctx.fillStyle = '#E6FAFF';
    const boxFontVp: number = isCompact ? Math.min(13.5, Math.max(10, boxH - 3)) : 16;
    this.ctx.font = `bold ${boxFontVp}vp monospace`;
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

  private drawSevenSegSegment(x: number, y: number, w: number, h: number, horizontal: boolean, color: string): void {
    const ctx = this.ctx;
    ctx.fillStyle = color;
    ctx.beginPath();
    if (horizontal) {
      const cap: number = Math.min(h * 0.5, w * 0.16);
      ctx.moveTo(x + cap, y);
      ctx.lineTo(x + w - cap, y);
      ctx.lineTo(x + w, y + h * 0.5);
      ctx.lineTo(x + w - cap, y + h);
      ctx.lineTo(x + cap, y + h);
      ctx.lineTo(x, y + h * 0.5);
    } else {
      const cap: number = Math.min(w * 0.5, h * 0.16);
      ctx.moveTo(x + w * 0.5, y);
      ctx.lineTo(x + w, y + cap);
      ctx.lineTo(x + w, y + h - cap);
      ctx.lineTo(x + w * 0.5, y + h);
      ctx.lineTo(x, y + h - cap);
      ctx.lineTo(x, y + cap);
    }
    ctx.closePath();
    ctx.fill();
  }

  private digitSegments(ch: string): number[] {
    // 0:a(top), 1:b(topR), 2:c(botR), 3:d(bot), 4:e(botL), 5:f(topL), 6:g(mid)
    if (ch === '0') return [0, 1, 2, 3, 4, 5];
    if (ch === '1') return [1, 2];
    if (ch === '2') return [0, 1, 6, 4, 3];
    if (ch === '3') return [0, 1, 6, 2, 3];
    if (ch === '4') return [5, 6, 1, 2];
    if (ch === '5') return [0, 5, 6, 2, 3];
    if (ch === '6') return [0, 5, 4, 3, 2, 6];
    if (ch === '7') return [0, 1, 2];
    if (ch === '8') return [0, 1, 2, 3, 4, 5, 6];
    if (ch === '9') return [0, 1, 2, 3, 5, 6];
    if (ch === 'c' || ch === 'C') return [6, 4, 3];
    return [];
  }

  private drawSevenSegDigit(ch: string, x: number, y: number, dw: number, dh: number, onColor: string, offColor: string): void {
    const t: number = Math.max(2.6, Math.min(dw * 0.21, dh * 0.11));
    const g: number = Math.max(1.2, t * 0.22);
    const halfH: number = (dh - t) * 0.5;
    const active: number[] = this.digitSegments(ch);

    const col = (segIdx: number): string => active.indexOf(segIdx) >= 0 ? onColor : offColor;

    // Horizontal segments: a(0), g(6), d(3)
    this.drawSevenSegSegment(x + t * 0.55 + g, y, dw - t * 1.1 - g * 2, t, true, col(0));
    this.drawSevenSegSegment(x + t * 0.55 + g, y + halfH, dw - t * 1.1 - g * 2, t, true, col(6));
    this.drawSevenSegSegment(x + t * 0.55 + g, y + dh - t, dw - t * 1.1 - g * 2, t, true, col(3));

    // Vertical segments: f(5), b(1), e(4), c(2)
    this.drawSevenSegSegment(x, y + t * 0.55 + g, t, halfH - t * 0.1 - g * 2, false, col(5));
    this.drawSevenSegSegment(x + dw - t, y + t * 0.55 + g, t, halfH - t * 0.1 - g * 2, false, col(1));
    this.drawSevenSegSegment(x, y + halfH + t * 0.55 + g, t, halfH - t * 0.1 - g * 2, false, col(4));
    this.drawSevenSegSegment(x + dw - t, y + halfH + t * 0.55 + g, t, halfH - t * 0.1 - g * 2, false, col(2));
  }

  private drawBigSevenSegMode(w: number, h: number, label: string): void {
    const ctx = this.ctx;
    const onColor: string = this.isQt ? '#2DC4E4' : (this.isNav ? '#6CE3AA' : '#E0F7FC');
    const offColor: string = this.isQt
      ? 'rgba(45,196,228,0.08)'
      : (this.isNav ? 'rgba(51,199,132,0.08)' : 'rgba(200,242,252,0.07)');
    const unitText: string = this.isQt ? 'QUANTUM' : 'VEL · M/S';
    const unitFontPx: number = Math.max(11, Math.min(20, Math.round(h * 0.11)));

    // Reserve clean area for the unit label below the tubes
    const padX: number = Math.max(6, w * 0.04);
    const padTop: number = Math.max(6, h * 0.07);
    const unitGap: number = Math.max(6, h * 0.04);
    const availW: number = Math.max(20, w - padX * 2);
    const availH: number = Math.max(24, h - padTop - unitFontPx - unitGap - 8);

    // Measure total width in digit-units (digit = 1.0, dot = 0.28, gap = 0.22)
    let totalUnits: number = 0;
    for (let i = 0; i < label.length; i++) {
      if (i > 0) {
        totalUnits += 0.22;
      }
      totalUnits += label[i] === '.' ? 0.28 : 1.0;
    }
    const maxDwByW: number = availW / Math.max(1.0, totalUnits);
    const maxDwByH: number = availH / 1.72;
    const dw: number = Math.max(10, Math.min(maxDwByW, maxDwByH));
    const dh: number = dw * 1.72;
    const gap: number = dw * 0.22;
    const dotW: number = dw * 0.28;
    const totalW: number = totalUnits * dw;

    let curX: number = (w - totalW) / 2;
    const topY: number = padTop + (availH - dh) / 2;

    // Slight crisp glow behind active segments only
    ctx.save();
    ctx.shadowColor = onColor;
    ctx.shadowBlur = Math.max(2, Math.min(8, dw * 0.12));
    for (let i = 0; i < label.length; i++) {
      const ch: string = label[i];
      if (ch === '.') {
        const dotSize: number = Math.max(3, Math.min(dw * 0.22, dh * 0.11));
        ctx.fillStyle = onColor;
        ctx.fillRect(curX + (dotW - dotSize) * 0.5, topY + dh - dotSize, dotSize, dotSize);
        curX += dotW + gap;
      } else {
        this.drawSevenSegDigit(ch, curX, topY, dw, dh, onColor, offColor);
        curX += dw + gap;
      }
    }
    ctx.restore();

    // Unit badge cleanly centered below the tubes
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = this.isQt ? '#2DC4E4' : (this.isNav ? '#5CD9A2' : '#7BC4D6');
    ctx.font = `bold ${unitFontPx}px monospace`;
    ctx.fillText(unitText, w / 2, topY + dh + unitGap + unitFontPx * 0.5);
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
    const label: string = this.isQt ? '0.2c' : `${Math.round(this.speedMps)}`;

    // Minimal giant 7-segment mode with unit label (tap anywhere on the gauge to toggle)
    if (this.bigNumberOnly) {
      this.drawBigSevenSegMode(w, h, label);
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
