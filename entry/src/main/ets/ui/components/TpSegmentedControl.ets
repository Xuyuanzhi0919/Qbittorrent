import { TpLayoutMath, TpMotion, TpRadius } from '../tokens/TpTokens';
import { TpHaptics } from '../utils/TpHaptics';

@Component
export struct TpSegmentedControl {
  @Prop items: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop icons: Resource[] = [];
  @Prop controlHeight: number = 40;
  @Prop fontSize: number = 13;
  onSelect: (index: number) => void = () => {};
  @State private barWidth: number = 0;

  private readonly trackPadding: number = 4;

  private getSafeIndex(): number {
    return TpLayoutMath.clampIndex(this.selectedIndex, this.items.length);
  }

  private getPillWidth(): number {
    return TpLayoutMath.computeSegmentItemWidth(this.barWidth, this.items.length, this.trackPadding);
  }

  private getPillOffset(): number {
    return TpLayoutMath.computeSegmentOffset(this.barWidth, this.items.length, this.getSafeIndex(), this.trackPadding);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.barWidth > 0 && this.items.length > 0) {
        Row()
          .width(this.getPillWidth())
          .height(this.controlHeight - this.trackPadding * 2)
          .backgroundColor($r('app.color.card_background'))
          .borderRadius(TpRadius.PILL)
          .shadow({
            radius: 10,
            color: $r('app.color.dashboard_shadow'),
            offsetX: 0,
            offsetY: 2
          })
          .translate({ x: this.getPillOffset() })
          .animation({ curve: TpMotion.springSnappy() })
      }

      Row() {
        ForEach(this.items, (label: string, index: number) => {
          Row({ space: 5 }) {
            if (index < this.icons.length) {
              SymbolGlyph(this.icons[index])
                .fontSize(this.fontSize + 1)
                .fontColor([this.getSafeIndex() === index ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
            }
            Text(label)
              .fontSize(this.fontSize)
              .fontWeight(this.getSafeIndex() === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.getSafeIndex() === index ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(this.controlHeight - this.trackPadding * 2)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(TpRadius.PILL)
          .onClick(() => {
            if (index !== this.selectedIndex) {
              TpHaptics.light();
              this.onSelect(index);
            }
          })
        }, (label: string, index: number) => `${index}_${label}`)
      }
      .width('100%')
      .height(this.controlHeight - this.trackPadding * 2)
    }
    .width('100%')
    .height(this.controlHeight)
    .padding(this.trackPadding)
    .backgroundColor($r('app.color.glass_bg_chip'))
    .borderRadius(TpRadius.PILL)
    .border({ width: 1, color: $r('app.color.glass_border') })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const w: number = Number(newArea.width);
      if (w > 0 && Math.abs(w - this.barWidth) > 0.5) {
        this.barWidth = w;
      }
    })
  }
}
