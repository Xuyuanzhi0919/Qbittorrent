@Component
export struct LoadingOverlay {
  @Prop visible: boolean = false;

  build() {
    if (this.visible) {
      Row() {
        Row() {
          LoadingProgress()
            .width(32)
            .height(32)
            .color($r('app.color.accent_color'))
        }
        .width(68)
        .height(68)
        .borderRadius(22)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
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
        .border({ width: 1, color: $r('app.color.modal_surface_border') })
        .shadow({ radius: 24, color: $r('app.color.modal_shadow'), offsetY: 8 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.dashboard_overlay'))
      .position({ x: 0, y: 0 })
    }
  }
}
