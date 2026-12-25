@Component
export struct CockpitButton {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop active: boolean = false;
  @Prop accent: string = '#2DC4E4';
  @Prop titleSize: number = 13;
  @Prop subSize: number = 10;
  @Prop iconSymbol: string = '';
  @Prop iconSize: number = 22;
  @Prop isPrimary: boolean = false;
  onPress: () => void = () => {};

  @State private pressed: boolean = false;

  private ledColor(): string {
    if (this.pressed) {
      return '#E8FAFF';
    }
    return this.active ? this.accent : '#1F313D';
  }

  private capBg(): string {
    if (this.pressed) {
      return this.active ? '#163D52' : '#101C26';
    }
    if (this.isPrimary) {
      return '#0F3347';
    }
    if (this.active) {
      if (this.accent === '#33C784') {
        return '#0B281E';
      }
      if (this.accent === '#E89A2C') {
        return '#2B1B06';
      }
      return '#0D293A';
    }
    return '#0B141D';
  }

  private capTopBevel(): string {
    if (this.pressed) {
      return '#050A0F';
    }
    if (this.active || this.isPrimary) {
      return '#486E82';
    }
    return '#213646';
  }

  private capBottomLip(): string {
    if (this.pressed) {
      return '#04080C';
    }
    return this.active ? '#05151E' : '#03070B';
  }

  build() {
    // Outer recessed mounting bezel (simulates panel cutout)
    Column() {
      // Raised physical keycap that depresses on touch
      Column({ space: this.isPrimary ? 4 : 2 }) {
        // Integrated aerospace LED indicator slit on top of keycap
        Row()
          .width(this.isPrimary ? '46%' : '38%')
          .height(this.isPrimary ? 4 : 3.5)
          .backgroundColor(this.ledColor())
          .border({
            width: 0.5,
            color: (this.active || this.pressed) ? '#FFFFFF44' : '#0A131A'
          })
          .shadow((this.active || this.pressed) ? {
            radius: this.pressed ? 10 : 7,
            color: this.ledColor(),
            offsetX: 0,
            offsetY: 0
          } : { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
          .margin({ bottom: this.isPrimary ? 2 : 1 })

        if (this.iconSymbol.length > 0) {
          Text(this.iconSymbol)
            .fontSize(this.iconSize)
            .fontColor(this.pressed ? '#FFFFFF' : this.accent)
            .lineHeight(this.iconSize + 2)
        }

        Text(this.title)
          .fontSize(this.titleSize)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(this.isPrimary ? 2.2 : 0.9)
          .fontColor(this.pressed ? '#FFFFFF' : ((this.active || this.isPrimary) ? '#DCF7FD' : '#7EA4B8'))
          .maxLines(1)

        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(this.subSize)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pressed ? '#B8EFFB' : (this.active ? this.accent : '#466778'))
            .maxLines(1)
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: 3, bottom: 2, left: 4, right: 4 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.capBg())
      .border({
        width: {
          top: this.pressed ? 1 : 1.5,
          left: 1,
          right: 1,
          bottom: this.pressed ? 1 : 4
        },
        color: {
          top: this.capTopBevel(),
          left: (this.active || this.isPrimary) ? '#25566E' : '#162A38',
          right: (this.active || this.isPrimary) ? '#25566E' : '#162A38',
          bottom: this.capBottomLip()
        }
      })
      .translate({ x: 0, y: this.pressed ? 2 : 0 })
      .scale({ x: this.pressed ? 0.975 : 1, y: this.pressed ? 0.975 : 1 })
      .animation({ duration: 85, curve: Curve.EaseOut })
    }
    .width('100%')
    .height('100%')
    .padding(2)
    .backgroundColor('#02060A')
    .border({
      width: 1,
      color: this.pressed ? this.accent : ((this.active || this.isPrimary) ? '#1F4B63' : '#10212D')
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      this.onPress();
    })
  }
}
