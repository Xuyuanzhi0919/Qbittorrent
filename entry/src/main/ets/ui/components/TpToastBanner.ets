import { TpMotion, TpRadius } from '../tokens/TpTokens';
import { TpToastType } from '../utils/TpToast';

@Component
export struct TpToastBanner {
  @Prop message: string = '';
  @Prop isError: boolean = false;
  @Prop toastType: TpToastType = 'info';
  @Prop bottomOffset: number = 24;
  @Prop fromTop: boolean = false;

  private getEffectiveType(): TpToastType {
    if (this.isError) {
      return 'error';
    }
    return this.toastType;
  }

  private getIconResource(): Resource {
    const t: TpToastType = this.getEffectiveType();
    if (t === 'error' || t === 'warning') {
      return $r('sys.symbol.exclamationmark_circle_fill');
    }
    if (t === 'success') {
      return $r('sys.symbol.checkmark_circle_fill');
    }
    return $r('sys.symbol.info_circle_fill');
  }

  private getIconColor(): Resource {
    const t: TpToastType = this.getEffectiveType();
    if (t === 'error') {
      return $r('app.color.error_color');
    }
    if (t === 'warning') {
      return $r('app.color.warning_color');
    }
    if (t === 'success') {
      return $r('app.color.success_color');
    }
    return $r('app.color.accent_color');
  }

  build() {
    if (this.message.length > 0) {
      Row({ space: 8 }) {
        SymbolGlyph(this.getIconResource())
          .fontSize(16)
          .fontColor([this.getIconColor()])
        Text(this.message)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .padding({ left: 15, right: 17, top: 10, bottom: 10 })
      .constraintSize({ maxWidth: 360 })
      .backgroundColor($r('app.color.modal_surface_bg'))
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .borderRadius(TpRadius.PILL)
      .border({ width: 1, color: $r('app.color.modal_surface_border') })
      .shadow({
        radius: 22,
        color: $r('app.color.modal_shadow'),
        offsetX: 0,
        offsetY: this.fromTop ? 6 : 8
      })
      .margin(this.fromTop
        ? { left: 20, right: 20 }
        : { left: 24, right: 24, bottom: this.bottomOffset })
      .transition(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: this.fromTop ? -18 : 18 }))
          .combine(TransitionEffect.scale({ x: 0.95, y: 0.95 }))
          .animation({ curve: TpMotion.springSnappy() })
      )
      .hitTestBehavior(HitTestMode.None)
    }
  }
}

@Component
export struct TpToastHost {
  @StorageProp('tpToastMessage') message: string = '';
  @StorageProp('tpToastType') toastType: string = 'info';
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;

  private resolveType(): TpToastType {
    if (this.toastType === 'error' || this.toastType === 'warning' || this.toastType === 'success') {
      return this.toastType;
    }
    return 'info';
  }

  build() {
    Column() {
      if (this.message.length > 0) {
        TpToastBanner({
          message: this.message,
          toastType: this.resolveType(),
          fromTop: true
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topAvoidHeight + 8 })
    .justifyContent(FlexAlign.Start)
    .alignItems(HorizontalAlign.Center)
    .hitTestBehavior(HitTestMode.None)
    .zIndex(999)
  }
}
