@Component
export struct ProgressBar {
  @Prop progress: number = 0;
  @Prop barHeight: number = 6;
  @Prop paused: boolean = false;
  @Prop showLabel: boolean = false;
  @State shimmerActive: boolean = false;

  aboutToAppear(): void {
    this.shimmerActive = true;
  }

  private isActivelyDownloading(): boolean {
    return !this.paused && this.progress > 0 && this.progress < 1.0;
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height('100%')
            .borderRadius(this.barHeight / 2)
            .backgroundColor(this.getProgressColor())

          if (this.isActivelyDownloading()) {
            Row()
              .width('42%')
              .height('100%')
              .borderRadius(this.barHeight / 2)
              .linearGradient({
                angle: 90,
                colors: [
                  ['#00FFFFFF', 0],
                  ['#70FFFFFF', 0.5],
                  ['#00FFFFFF', 1]
                ]
              })
              .translate({ x: this.shimmerActive ? '240%' : '-120%' })
              .animation({
                duration: 1800,
                curve: Curve.EaseInOut,
                iterations: -1,
                playMode: PlayMode.Normal
              })
          }
        }
        .width(`${Math.max(0, Math.min(1, this.progress)) * 100}%`)
        .height('100%')
        .borderRadius(this.barHeight / 2)
        .clip(true)
        .animation({ duration: 360, curve: Curve.FastOutSlowIn })
      }
      .width('100%')
      .height(this.barHeight)
      .borderRadius(this.barHeight / 2)
      .backgroundColor($r('app.color.progress_background'))
      .clip(true)

      if (this.showLabel) {
        Text(`${(Math.max(0, Math.min(1, this.progress)) * 100).toFixed(1)}%`)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .textAlign(TextAlign.End)
      }
    }
  }

  private getProgressColor(): Resource {
    if (this.paused) {
      return $r('app.color.state_paused');
    }
    if (this.progress >= 1.0) {
      return $r('app.color.progress_complete');
    }
    return $r('app.color.progress_active');
  }
}
