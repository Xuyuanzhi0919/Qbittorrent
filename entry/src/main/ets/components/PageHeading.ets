// Preserve SVG transparency when adapting monochrome strokes to the system theme (normalized 0..1 offsets).
export function iconTint(dark: boolean): ColorFilter {
  return new ColorFilter([
    0, 0, 0, 0, dark ? 241 / 255 : 24 / 255,
    0, 0, 0, 0, dark ? 245 / 255 : 36 / 255,
    0, 0, 0, 0, dark ? 249 / 255 : 49 / 255,
    0, 0, 0, 1, 0
  ]);
}

@Component
export struct PageHeading {
  @Prop title: string = '';
  onBack: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(17)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(34).height(34).justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .accessibilityLevel('yes').accessibilityText('返回').onClick(this.onBack)
      Text(this.title).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
    }
    .height(38)
  }
}
