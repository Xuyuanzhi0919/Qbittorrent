import { TpMotion, TpRadius } from '../tokens/TpTokens';

@Component
export struct TpToastBanner {
  @Prop message: string = '';
  @Prop isError: boolean = false;
  @Prop bottomOffset: number = 24;

  build() {
    if (this.message.length > 0) {
      Row({ space: 8 }) {
        SymbolGlyph(this.isError ? $r('sys.symbol.exclamationmark_circle_fill') : $r('sys.symbol.checkmark_circle_fill'))
          .fontSize(15)
          .fontColor([this.isError ? $r('app.color.error_color') : $r('app.color.accent_color')])
        Text(this.message)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .padding({ left: 16, right: 18, top: 10, bottom: 10 })
      .backgroundColor($r('app.color.modal_surface_bg'))
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .borderRadius(TpRadius.PILL)
      .border({ width: 1, color: $r('app.color.modal_surface_border') })
      .shadow({
        radius: 20,
        color: $r('app.color.modal_shadow'),
        offsetX: 0,
        offsetY: 8
      })
      .margin({ left: 24, right: 24, bottom: this.bottomOffset })
      .transition(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 18 }))
          .animation({ curve: TpMotion.springSnappy() })
      )
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
