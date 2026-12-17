import { TpCardModifier, TpPressModifier } from '../modifiers/TpModifiers';
import { TpRadius } from '../tokens/TpTokens';
import { TpHaptics } from '../utils/TpHaptics';

@Component
export struct TpEmptyCard {
  @Prop icon: Resource = $r('sys.symbol.doc_text');
  @Prop title: string = '暂无数据';
  @Prop subtitle: string = '';
  @Prop actionLabel: string = '';
  @StorageProp('darkMode') darkMode: boolean = false;
  onAction: () => void = () => {};

  private cardMod: TpCardModifier = new TpCardModifier(TpRadius.CARD_LG, true, false);
  private pressMod: TpPressModifier = new TpPressModifier(0.96);

  build() {
    Column({ space: 12 }) {
      // Bespoke 3D Frosted Glass Transparent Sculpture (native base/dark PNG switching)
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image($r('app.media.tp_empty_glass'))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)

        Row() {
          SymbolGlyph(this.icon)
            .fontSize(13)
            .fontColor([Color.White])
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor($r('app.color.accent_color'))
        .border({ width: 1.5, color: $r('app.color.card_background') })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .margin({ right: 6, bottom: 6 })
      }
      .width(104)
      .height(104)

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
