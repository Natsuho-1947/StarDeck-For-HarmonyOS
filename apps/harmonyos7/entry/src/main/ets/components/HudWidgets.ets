import { SegmentedHudBar } from './CockpitGauges';

@Component
export struct AnnunciatorLamp {
  @Prop label: string = '';
  @Prop status: string = 'OFF';
  @Prop flashPhase: boolean = false;

  private borderTopColor(): string {
    if (this.status === 'NOMINAL') {
      return '#33C784';
    }
    if (this.status === 'MINOR_FLASHING') {
      return this.flashPhase ? '#E89A2C' : '#5E3D0F';
    }
    if (this.status === 'MINOR_ON') {
      return '#E89A2C';
    }
    if (this.status === 'MAJOR_FLASHING') {
      return this.flashPhase ? '#FF5D66' : '#5A1318';
    }
    if (this.status === 'MAJOR_ON') {
      return '#DF3E47';
    }
    return '#2A3F4E';
  }

  private bgColor(): string {
    if (this.status === 'NOMINAL') {
      return '#0B2119';
    }
    if (this.status === 'MINOR_FLASHING') {
      return this.flashPhase ? '#332006' : '#160E03';
    }
    if (this.status === 'MINOR_ON') {
      return '#261805';
    }
    if (this.status === 'MAJOR_FLASHING') {
      return this.flashPhase ? '#4A1015' : '#1B0608';
    }
    if (this.status === 'MAJOR_ON') {
      return '#340B0F';
    }
    return '#060C12';
  }

  private textColor(): string {
    if (this.status === 'NOMINAL') {
      return '#6CE3AA';
    }
    if (this.status === 'MINOR_FLASHING' || this.status === 'MINOR_ON') {
      return '#F6BC66';
    }
    if (this.status === 'MAJOR_FLASHING' || this.status === 'MAJOR_ON') {
      return '#FFE4E6';
    }
    return '#415A6B';
  }

  build() {
    Text(this.label)
      .width('100%')
      .height(28)
      .minFontSize(10)
      .maxFontSize(11)
      .maxLines(1)
      .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .fontWeight(FontWeight.Bold)
      .letterSpacing(0.8)
      .textAlign(TextAlign.Center)
      .fontColor(this.textColor())
      .backgroundColor(this.bgColor())
      .border({
        width: { top: 2.5, left: 1, right: 1, bottom: 1 },
        color: this.borderTopColor()
      })
  }
}

@Component
export struct QuantumStatePillView {
  @Prop label: string = '';
  @Prop active: boolean = false;
  @Prop accent: string = '#2DC4E4';

  build() {
    Text(this.label)
      .width('100%')
      .minFontSize(10)
      .maxFontSize(10)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .fontWeight(FontWeight.Bold)
      .textAlign(TextAlign.Center)
      .padding({ top: 4, bottom: 4 })
      .fontColor(this.active ? '#000000' : '#4B6F82')
      .backgroundColor(this.active ? this.accent : '#040B12')
      .border({ width: 1, color: this.active ? this.accent : '#163245' })
  }
}

@Component
export struct ReadOnlyBreakerView {
  @Prop title: string = '';
  @Prop zh: string = '';
  @Prop isOn: boolean = false;

  build() {
    Column({ space: 2 }) {
      Row() {
        Row()
          .width(12)
          .height(3)
          .backgroundColor(this.isOn ? '#2DC4E4' : '#243542')
        Blank()
        Text('RO')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#5B7585')
          .padding({ left: 3, right: 3, top: 1, bottom: 1 })
          .border({ width: 1, color: '#274050' })
      }
      .width('100%')

      Text(this.title)
        .width('100%')
        .minFontSize(10)
        .maxFontSize(12)
        .maxLines(1)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontWeight(FontWeight.Bold)
        .fontColor(this.isOn ? '#A6DCEB' : '#586F7D')
      Text(`${this.zh} · ${this.isOn ? 'ON' : 'OFF'}`)
        .width('100%')
        .minFontSize(10)
        .maxFontSize(10)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor(this.isOn ? '#5FB7CC' : '#4B5F6B')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 7, right: 7, top: 6, bottom: 6 })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#040A10')
    .border({ width: 1, color: this.isOn ? '#1B4358' : '#13222C' })
  }
}

@Component
export struct VitalMetricTile {
  @Prop label: string = '';
  @Prop valueText: string = '';
  @Prop percent: number = -1;
  @Prop accent: string = '#D8F5FC';

  build() {
    Column({ space: 8 }) {
      Text(this.label)
        .width('100%').minFontSize(10).maxFontSize(11).maxLines(1)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor('#6CA4BA').letterSpacing(0.6)
      Text(this.valueText)
        .width('100%').minFontSize(10).maxFontSize(26).maxLines(1)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .fontWeight(FontWeight.Bold).fontColor(this.accent)
      if (this.percent >= 0) {
        SegmentedHudBar({ percent: this.percent, segments: 12, barColor: this.accent, barHeight: 7 })
      }
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#03080D')
    .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
  }
}
