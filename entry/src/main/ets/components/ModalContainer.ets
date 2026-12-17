import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';

@Builder
function emptyModalBuilder() {
}

@Component
export struct FloatingBottomSheet {
  onDismiss: () => void = () => {};
  @Prop showDragHandle: boolean = true;
  @BuilderParam content: () => void = emptyModalBuilder;

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.dashboard_overlay'))
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
        )
        .onClick(() => {
          this.onDismiss();
        })

      Column({ space: 0 }) {
        if (this.showDragHandle) {
          Row()
            .width(38)
            .height(4)
            .backgroundColor($r('app.color.modal_handle'))
            .borderRadius(999)
            .alignSelf(ItemAlign.Center)
            .margin({ top: 10, bottom: 12 })
        }

        this.content()
      }
      .width('95%')
      .constraintSize({ maxWidth: 520 })
      .padding({
        left: 20,
        right: 20,
        top: this.showDragHandle ? 0 : 18,
        bottom: 24
      })
      .linearGradient({
        angle: 180,
        colors: [
          [$r('app.color.modal_surface_top'), 0.0],
          [$r('app.color.modal_surface_bottom'), 1.0]
        ]
      })
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .borderRadius(28)
      .border({ width: 1, color: $r('app.color.modal_surface_border') })
      .shadow({
        radius: 36,
        color: $r('app.color.modal_shadow'),
        offsetX: 0,
        offsetY: 12
      })
      .visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({
            sourceType: hdsEffect.PointLightSourceType.NONE,
            illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
          })
          .buildEffect()
      )
      .clip(true)
      .margin({ bottom: 16 })
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.translate({ y: 420 })
            .combine(TransitionEffect.OPACITY)
            .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
            .animation({ curve: curves.springMotion(0.36, 0.86) }),
          TransitionEffect.translate({ y: 360 })
            .combine(TransitionEffect.OPACITY)
            .animation({ duration: 200, curve: Curve.EaseIn })
        )
      )
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct CenterAlertDialog {
  onDismiss: () => void = () => {};
  @Prop iconResource: Resource | undefined = undefined;
  @Prop iconColor: ResourceColor = $r('app.color.error_color');
  @Prop iconBgColor: ResourceColor = $r('app.color.dashboard_surface_danger');
  @BuilderParam content: () => void = emptyModalBuilder;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.dashboard_overlay'))
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
        )
        .onClick(() => {
          this.onDismiss();
        })

      Column({ space: 14 }) {
        if (this.iconResource !== undefined) {
          Row() {
            SymbolGlyph(this.iconResource)
              .fontSize(22)
              .fontColor([this.iconColor])
          }
          .width(48)
          .height(48)
          .borderRadius(24)
          .backgroundColor(this.iconBgColor)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }

        this.content()
      }
      .width(308)
      .padding(22)
      .linearGradient({
        angle: 180,
        colors: [
          [$r('app.color.modal_surface_top'), 0.0],
          [$r('app.color.modal_surface_bottom'), 1.0]
        ]
      })
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .borderRadius(28)
      .border({ width: 1, color: $r('app.color.modal_surface_border') })
      .shadow({
        radius: 36,
        color: $r('app.color.modal_shadow'),
        offsetX: 0,
        offsetY: 14
      })
      .visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({
            sourceType: hdsEffect.PointLightSourceType.NONE,
            illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
          })
          .buildEffect()
      )
      .clip(true)
      .alignItems(HorizontalAlign.Center)
      .transition(
        TransitionEffect.asymmetric(
          TransitionEffect.OPACITY
            .combine(TransitionEffect.scale({ x: 0.88, y: 0.88 }))
            .animation({ curve: curves.springMotion(0.32, 0.82) }),
          TransitionEffect.OPACITY
            .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
            .animation({ duration: 160, curve: Curve.EaseIn })
        )
      )
    }
    .width('100%')
    .height('100%')
  }
}
