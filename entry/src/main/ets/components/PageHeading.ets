// Preserve SVG transparency when adapting monochrome strokes to the system theme.
export function iconTint(dark: boolean): ColorFilter {
  return new ColorFilter([
    0, 0, 0, 0, dark ? 241 : 24,
    0, 0, 0, 0, dark ? 245 : 36,
    0, 0, 0, 0, dark ? 249 : 49,
    0, 0, 0, 1, 0
  ]);
}

@Component
export struct PageHeading {
  @StorageProp('darkMode') darkMode: boolean = false;
  @Prop title: string = '';
  onBack: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Row() {
        Image($r('app.media.tp_back')).width(16).height(16).supportSvg2(true).colorFilter(iconTint(this.darkMode))
      }
      .width(34).height(34).justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .accessibilityLevel('yes').accessibilityText('返回').onClick(this.onBack)
      Text(this.title).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
    }
    .height(38)
  }
}
