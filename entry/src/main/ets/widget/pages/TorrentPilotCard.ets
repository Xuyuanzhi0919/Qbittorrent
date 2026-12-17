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

  build() {
    Column({ space: 8 }) {
      // Header bar: Brand + Status pill + Refresh
      Row({ space: 6 }) {
        Text('TorrentPilot')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0F172A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(this.serverStatus)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0A59F7')
          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
          .backgroundColor('#EBF3FF')
          .borderRadius(999)

        Text('+ 添加')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#0A59F7')
          .borderRadius(999)
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: {
                targetPage: 'AddTorrent'
              }
            });
          })

        Text('↻')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0A59F7')
          .padding({ left: 4, right: 2 })
          .onClick(() => {
            postCardAction(this, {
              action: 'message',
              params: {
                action: 'refresh'
              }
            });
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Speed metrics row
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('下载')
            .fontSize(10)
            .fontColor('#64748B')
          Text(this.dlSpeedText)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0A59F7')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .padding({ left: 10, right: 8, top: 7, bottom: 7 })
        .backgroundColor('#F4F8FF')
        .borderRadius(12)

        Column({ space: 2 }) {
          Text('上传')
            .fontSize(10)
            .fontColor('#64748B')
          Text(this.ulSpeedText)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#16A34A')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .padding({ left: 10, right: 8, top: 7, bottom: 7 })
        .backgroundColor('#F0FDF4')
        .borderRadius(12)
      }
      .width('100%')

      // Top active task + progress bar
      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(this.topTaskName)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1E293B')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(`${this.topTaskProgress}%`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0A59F7')
        }
        .width('100%')

        Progress({ value: this.topTaskProgress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(5)
          .color('#0A59F7')
          .backgroundColor('#E2E8F0')
          .borderRadius(3)

        Row({ space: 6 }) {
          Text(`活跃 ${this.activeCount}/${this.totalCount}`)
            .fontSize(10)
            .fontColor('#64748B')
          Blank()
          Text('龟速')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#D97706')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#FEF3C7')
            .borderRadius(999)
            .onClick(() => {
              postCardAction(this, {
                action: 'router',
                abilityName: 'EntryAbility',
                params: {
                  widgetQuickAction: 'toggleAltSpeed'
                }
              });
            })
          Text(this.activeCount > 0 ? '暂停' : '继续')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0A59F7')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#EBF3FF')
            .borderRadius(999)
            .onClick(() => {
              postCardAction(this, {
                action: 'router',
                abilityName: 'EntryAbility',
                params: {
                  widgetQuickAction: 'togglePauseAll'
                }
              });
            })
          Text(this.updatedTime)
            .fontSize(9)
            .fontColor('#94A3B8')
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor('#FFFFFF')
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: {
          targetPage: 'Dashboard'
        }
      });
    })
  }
}
