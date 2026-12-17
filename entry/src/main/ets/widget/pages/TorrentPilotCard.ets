let widgetStorage = new LocalStorage();

@Entry(widgetStorage)
@Component
struct TorrentPilotCard {
  @LocalStorageProp('dlSpeedText') dlSpeedText: string = '0 B/s';
  @LocalStorageProp('ulSpeedText') ulSpeedText: string = '0 B/s';
  @LocalStorageProp('activeCount') activeCount: number = 0;
  @LocalStorageProp('totalCount') totalCount: number = 0;
  @LocalStorageProp('topTaskName') topTaskName: string = '点击打开 TorrentPilot';
  @LocalStorageProp('topTaskProgress') topTaskProgress: number = 0;
  @LocalStorageProp('serverStatus') serverStatus: string = '待同步';
  @LocalStorageProp('updatedTime') updatedTime: string = '--:--';
  @LocalStorageProp('isWideCard') isWideCard: boolean = false;

  @State pulseOn: boolean = false;
  @State refreshAngle: number = 0;
  @State cardAppeared: boolean = false;

  aboutToAppear(): void {
    this.cardAppeared = true;
    this.pulseOn = true;
  }

  private isOnline(): boolean {
    return this.serverStatus !== '离线' && this.serverStatus !== '待同步';
  }

  private triggerRefresh(): void {
    this.refreshAngle += 360;
    postCardAction(this, {
      action: 'message',
      params: {
        action: 'refresh'
      }
    });
  }

  private openRoute(targetPage: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        targetPage: targetPage
      }
    });
  }

  private triggerQuickAction(actionName: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        widgetQuickAction: actionName
      }
    });
  }

  @Builder
  ambientBackdrop() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 145,
          colors: [
            [$r('app.color.dashboard_surface_info'), 0],
            [$r('app.color.card_background'), 0.58],
            [$r('app.color.card_background'), 1]
          ]
        })

      // Soft ambient corner aura orb
      Row()
        .width(96)
        .height(96)
        .borderRadius(48)
        .backgroundColor($r('app.color.accent_color'))
        .opacity(0.10)
        .blur(26)
        .margin({ top: -28, right: -24 })
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  @Builder
  statusDot() {
    Row()
      .width(7)
      .height(7)
      .borderRadius(3.5)
      .backgroundColor(this.isOnline() ? $r('app.color.success_color') : $r('app.color.text_hint'))
      .scale({ x: this.pulseOn && this.activeCount > 0 ? 1.25 : 0.9, y: this.pulseOn && this.activeCount > 0 ? 1.25 : 0.9 })
      .opacity(this.pulseOn ? 1 : 0.55)
      .animation({
        duration: 1400,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      })
  }

  @Builder
  compactSquareLayout() {
    Column() {
      // Layer 1: Minimal Header (Dot + Brand + Rotating Refresh)
      Row({ space: 6 }) {
        this.statusDot()
        Text('TorrentPilot')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row() {
          Text('↻')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_color'))
            .rotate({ angle: this.refreshAngle })
            .animation({ duration: 520, curve: Curve.FastOutSlowIn })
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.triggerRefresh();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Layer 2: Hero Speed Focal Point (Clean, zero nested boxes)
      Column({ space: 3 }) {
        Text(this.dlSpeedText)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .letterSpacing(-0.5)

        Row({ space: 6 }) {
          Text(`↑ ${this.ulSpeedText}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.upload_color'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.activeCount > 0) {
            Text(`· ${this.activeCount} 活跃`)
              .fontSize(10)
              .fontColor($r('app.color.text_hint'))
              .maxLines(1)
          }
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      // Layer 3: Slim Progress Footer
      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(this.topTaskName)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(`${this.topTaskProgress}%`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_color'))
        }
        .width('100%')

        Progress({ value: this.topTaskProgress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color($r('app.color.accent_color'))
          .backgroundColor($r('app.color.dashboard_progress_track'))
          .style({ enableSmoothEffect: true })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  wideTelemetryLayout() {
    Row({ space: 14 }) {
      // Left Telemetry Column: Status -> Hero Speed -> Task Bar
      Column() {
        Row({ space: 6 }) {
          this.statusDot()
          Text('TorrentPilot')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.activeCount > 0 ? `${this.activeCount} 进行中` : this.serverStatus)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Column({ space: 3 }) {
          Text(this.dlSpeedText)
            .fontSize(25)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .letterSpacing(-0.6)

          Text(`↑ ${this.ulSpeedText}  ·  共 ${this.totalCount} 项`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.upload_color'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 5 }) {
          Text(this.topTaskName)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Progress({ value: this.topTaskProgress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(4)
            .color($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_progress_track'))
            .style({ enableSmoothEffect: true })
        }
        .width('100%')
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      // Right Visual Column: Circular Progress Ring + 2 Clean Action Pills
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Progress({ value: this.topTaskProgress, total: 100, type: ProgressType.Ring })
            .width(58)
            .height(58)
            .color($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_progress_track'))
            .style({ strokeWidth: 5, enableSmoothEffect: true })

          Column({ space: 1 }) {
            Text(`${this.topTaskProgress}%`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('主任务')
              .fontSize(8)
              .fontColor($r('app.color.text_hint'))
          }
          .alignItems(HorizontalAlign.Center)
        }
        .onClick(() => {
          this.triggerRefresh();
        })

        Row({ space: 6 }) {
          Text('+')
            .width(28)
            .height(28)
            .textAlign(TextAlign.Center)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(14)
            .onClick(() => {
              this.openRoute('AddTorrent');
            })

          Text(this.activeCount > 0 ? '暂停' : '继续')
            .height(28)
            .padding({ left: 10, right: 10 })
            .textAlign(TextAlign.Center)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(14)
            .onClick(() => {
              this.triggerQuickAction('togglePauseAll');
            })
        }
        .alignItems(VerticalAlign.Center)
      }
      .width(92)
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.ambientBackdrop()

      if (this.isWideCard) {
        this.wideTelemetryLayout()
      } else {
        this.compactSquareLayout()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.card_background'))
    .opacity(this.cardAppeared ? 1 : 0.85)
    .animation({ duration: 280, curve: Curve.EaseOut })
    .onClick(() => {
      this.openRoute('Dashboard');
    })
  }
}
