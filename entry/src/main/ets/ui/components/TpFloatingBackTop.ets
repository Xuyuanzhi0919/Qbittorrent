import { TpMotion } from '../tokens/TpTokens';
import { TpPressModifier, TpRimLightModifier } from '../modifiers/TpModifiers';
import { TpHaptics } from '../utils/TpHaptics';

@Component
export struct TpFloatingBackTop {
  @Prop visible: boolean = false;
  @Prop bottomOffset: number = 24;
  @Prop rightOffset: number = 18;
  onBackTop: () => void = () => {};
  @State private iconTick: number = 0;

  private pressMod: TpPressModifier = new TpPressModifier(0.9);
  private rimMod: TpRimLightModifier = new TpRimLightModifier();

  build() {
    if (this.visible) {
      Row() {
        SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
          .fontSize(18)
          .fontColor([$r('app.color.text_primary')])
          .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.iconTick)
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.modal_surface_bg'))
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .border({ width: 1, color: $r('app.color.modal_surface_border') })
      .shadow({
        radius: 18,
        color: $r('app.color.modal_shadow'),
        offsetX: 0,
        offsetY: 6
      })
      .attributeModifier(this.rimMod)
      .attributeModifier(this.pressMod)
      .margin({ right: this.rightOffset, bottom: this.bottomOffset })
      .accessibilityLevel('yes')
      .accessibilityText('返回顶部')
      .transition(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 0.78, y: 0.78 }))
          .animation({ curve: TpMotion.springSnappy() })
      )
      .onClick(() => {
        TpHaptics.light();
        this.iconTick += 1;
        this.onBackTop();
      })
    }
  }
}
