import { TpHaptics } from '../utils/TpHaptics';
import { TpPressModifier } from '../modifiers/TpModifiers';

@Builder
function emptyTopBarTrailing() {
}

@Component
export struct TpTopBar {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop showBack: boolean = true;
  onBack: () => void = () => {};
  @BuilderParam trailing: () => void = emptyTopBarTrailing;

  private pressMod: TpPressModifier = new TpPressModifier(0.92);

  build() {
    Row({ space: 10 }) {
      if (this.showBack) {
        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(17)
            .fontColor([$r('app.color.text_primary')])
        }
        .width(36)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.glass_bg_elevated'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.glass_border') })
        .attributeModifier(this.pressMod)
        .accessibilityLevel('yes')
        .accessibilityText('返回')
        .onClick(() => {
          TpHaptics.light();
          this.onBack();
        })
      }

      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      this.trailing()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}
