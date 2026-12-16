@Component
export struct TpAuroraBackdrop {
  @Prop animated: boolean = true;
  @Prop primaryOrbSize: number = 240;
  @Prop secondaryOrbSize: number = 190;
  @State private orbPulse: boolean = false;

  aboutToAppear(): void {
    if (this.animated) {
      this.getUIContext().animateTo(
        { duration: 4600, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate },
        () => {
          this.orbPulse = true;
        }
      );
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 168,
          colors: [
            [$r('app.color.page_gradient_top'), 0.0],
            [$r('app.color.page_gradient_mid'), 0.36],
            [$r('app.color.page_background'), 0.82]
          ]
        })

      Row()
        .width(this.primaryOrbSize)
        .height(this.primaryOrbSize)
        .borderRadius(this.primaryOrbSize / 2)
        .backgroundColor($r('app.color.dashboard_decor_primary'))
        .opacity(this.orbPulse ? 0.52 : 0.28)
        .scale({ x: this.orbPulse ? 1.07 : 0.96, y: this.orbPulse ? 1.07 : 0.96 })
        .blur(56)
        .position({ x: '52%', y: -52 })

      Row()
        .width(this.secondaryOrbSize)
        .height(this.secondaryOrbSize)
        .borderRadius(this.secondaryOrbSize / 2)
        .backgroundColor($r('app.color.dashboard_decor_secondary'))
        .opacity(this.orbPulse ? 0.28 : 0.48)
        .scale({ x: this.orbPulse ? 0.95 : 1.05, y: this.orbPulse ? 0.95 : 1.05 })
        .blur(50)
        .position({ x: -50, y: 180 })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
