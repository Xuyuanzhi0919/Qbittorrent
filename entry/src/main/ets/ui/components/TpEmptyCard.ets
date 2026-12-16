import { TpCardModifier, TpPressModifier } from '../modifiers/TpModifiers';
import { TpRadius } from '../tokens/TpTokens';
import { TpHaptics } from '../utils/TpHaptics';

@Component
export struct TpEmptyCard {
  @Prop icon: Resource = $r('sys.symbol.doc_text');
  @Prop title: string = '暂无数据';
  @Prop subtitle: string = '';
  @Prop actionLabel: string = '';
  onAction: () => void = () => {};

  private cardMod: TpCardModifier = new TpCardModifier(TpRadius.CARD_LG, true, false);
  private pressMod: TpPressModifier = new TpPressModifier(0.96);

  build() {
    Column({ space: 12 }) {
      Row() {
        SymbolGlyph(this.icon)
          .fontSize(26)
          .fontColor([$r('app.color.accent_color')])
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .backgroundColor($r('app.color.dashboard_surface_info'))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)

      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)

      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .lineHeight(20)
      }

      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .height(40)
          .padding({ left: 22, right: 22 })
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color'))
          .borderRadius(TpRadius.PILL)
          .margin({ top: 4 })
          .attributeModifier(this.pressMod)
          .onClick(() => {
            TpHaptics.light();
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 32, bottom: 32 })
    .alignItems(HorizontalAlign.Center)
    .attributeModifier(this.cardMod)
  }
}
