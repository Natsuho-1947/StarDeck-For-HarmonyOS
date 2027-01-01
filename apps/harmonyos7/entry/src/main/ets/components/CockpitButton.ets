import { triggerHapticTick } from '../utils/Haptics';

@Component
export struct CockpitButton {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop active: boolean = false;
  // 'off' | 'on' | 'transition' | 'warn' | 'alert'
  @Prop ledMode: string = 'off';
  @Prop flashPhase: boolean = false;
  @Prop accent: string = '#2DC4E4';
  @Prop titleSize: number = 13;
  @Prop subSize: number = 10;
  @Prop iconSymbol: string = '';
  @Prop iconSize: number = 22;
  @Prop isPrimary: boolean = false;
  onPress: () => void = () => {};

  @State private pressed: boolean = false;

  private resolvedLedMode(): string {
    if (this.ledMode !== 'off') {
      return this.ledMode;
    }
    return this.active ? 'on' : 'off';
  }

  private ledIsLit(): boolean {
    const mode: string = this.resolvedLedMode();
    if (this.pressed) {
      return true;
    }
    if (mode === 'on' || mode === 'warn') {
      return true;
    }
    if (mode === 'transition' || mode === 'alert') {
      return this.flashPhase;
    }
    return false;
  }

  private ledColor(): string {
    if (this.pressed) {
      return '#E8FAFF';
    }
    const mode: string = this.resolvedLedMode();
    if (mode === 'alert') {
      return this.flashPhase ? '#FF4D57' : '#3B1115';
    }
    if (mode === 'transition') {
      return this.flashPhase ? '#FFB038' : '#3A2608';
    }
    if (mode === 'warn') {
      return '#E89A2C';
    }
    if (mode === 'on') {
      return this.accent;
    }
    // Completely off indicator slit
    return '#152028';
  }

  private capBg(): string {
    if (this.pressed) {
      return '#133142';
    }
    const mode: string = this.resolvedLedMode();
    if (this.isPrimary) {
      return '#0F2E40';
    }
    if (mode === 'alert') {
      return this.flashPhase ? '#2D0E12' : '#160B0E';
    }
    if (mode === 'transition' || mode === 'warn') {
      return '#21180A';
    }
    if (mode === 'on') {
      if (this.accent === '#33C784') {
        return '#0B231B';
      }
      if (this.accent === '#E89A2C') {
        return '#241807';
      }
      if (this.accent === '#DF3E47') {
        return '#2C1014';
      }
      return '#0C2433';
    }
    // Keep inactive keycaps clearly legible (never murky/broken dark!)
    return '#0E1924';
  }

  private borderAccent(): string {
    const mode: string = this.resolvedLedMode();
    if (this.pressed) {
      return '#E8FAFF';
    }
    if (mode === 'alert') {
      return '#DF3E47';
    }
    if (mode === 'transition' || mode === 'warn') {
      return '#E89A2C';
    }
    if (mode === 'on' || this.isPrimary) {
      return this.accent;
    }
    return '#233A4B';
  }

  build() {
    // Outer recessed bezel cutout
    Column() {
      // Physical raised keycap with TOP-ANCHORED LED slit + centered label
      Stack({ alignContent: Alignment.Top }) {
        // Keycap body with centered text (never collides with top LED!)
        Column({ space: 2 }) {
          if (this.iconSymbol.length > 0) {
            Text(this.iconSymbol)
              .fontSize(this.iconSize)
              .fontColor(this.pressed ? '#FFFFFF' : this.accent)
              .lineHeight(this.iconSize + 2)
          }

          Text(this.title)
            .width('100%')
            .minFontSize(10)
            .maxFontSize(Math.max(10, this.titleSize))
            .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(this.isPrimary ? 2.2 : 0.7)
            .fontColor(this.pressed ? '#FFFFFF' : ((this.resolvedLedMode() !== 'off' || this.isPrimary) ? '#E6FAFF' : '#B5CAD6'))
            .textAlign(TextAlign.Center)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.subtitle.length > 0) {
            Text(this.subtitle)
              .width('100%')
              .minFontSize(10)
              .maxFontSize(Math.max(10, this.subSize))
              .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
              .fontWeight(FontWeight.Medium)
              .textAlign(TextAlign.Center)
              .fontColor(
                this.pressed
                  ? '#C4F2FC'
                  : (this.resolvedLedMode() === 'transition' || this.resolvedLedMode() === 'warn')
                    ? '#F6BC66'
                    : (this.resolvedLedMode() === 'alert'
                      ? '#FF8A91'
                      : (this.resolvedLedMode() === 'on'
                        ? (this.accent === '#DF3E47' ? '#FF7B83' : this.accent)
                        : '#6E8D9E'))
              )
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
        .height('100%')
        .padding({ top: 14, bottom: 4, left: 4, right: 4 })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // LED indicator slit strictly anchored at the very TOP edge of the keycap
        Row()
          .width(this.isPrimary ? '48%' : '42%')
          .height(this.isPrimary ? 5 : 4)
          .margin({ top: 6 })
          .backgroundColor(this.ledColor())
          .border({
            width: 0.6,
            color: this.ledIsLit() ? '#FFFFFF55' : '#0B1318'
          })
          .shadow(this.ledIsLit() ? {
            radius: this.pressed ? 12 : 8,
            color: this.ledColor(),
            offsetX: 0,
            offsetY: 0
          } : { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.capBg())
      .border({
        width: {
          top: this.pressed ? 1 : 1.5,
          left: 1,
          right: 1,
          bottom: this.pressed ? 1 : 4
        },
        color: {
          top: this.pressed ? '#050A0F' : this.borderAccent(),
          left: this.resolvedLedMode() !== 'off' ? (this.accent === '#DF3E47' ? '#6B2830' : '#24526B') : '#1B3040',
          right: this.resolvedLedMode() !== 'off' ? (this.accent === '#DF3E47' ? '#6B2830' : '#24526B') : '#1B3040',
          bottom: this.pressed ? '#04080C' : '#03060A'
        }
      })
      .translate({ x: 0, y: this.pressed ? 2.5 : 0 })
      .scale({ x: this.pressed ? 0.97 : 1, y: this.pressed ? 0.97 : 1 })
      .animation({ duration: 85, curve: Curve.EaseOut })
    }
    .width('100%')
    .height('100%')
    .padding(2)
    .backgroundColor('#02060A')
    .border({
      width: 1,
      color: this.pressed ? this.accent : '#10212D'
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      triggerHapticTick(this.accent === '#DF3E47' ? 24 : 15);
      this.onPress();
    })
  }
}
