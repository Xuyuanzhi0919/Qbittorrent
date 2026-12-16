import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { ProgressBar } from './ProgressBar';
import { TorrentInfo } from '../model/TorrentInfo';
import { FormatUtils } from '../common/utils/FormatUtils';

@Component
export struct TorrentListItem {
  @Prop torrent: TorrentInfo = new TorrentInfo();
  @Prop selectionMode: boolean = false;
  @Prop isSelected: boolean = false;
  @State isPressed: boolean = false;
  onItemClick?: (hash: string) => void;
  onToggleSelect?: (hash: string) => void;

  private getFirstTag(): string {
    if (!this.torrent.tags || this.torrent.tags.trim().length === 0) {
      return '';
    }
    const parts: string[] = this.torrent.tags.split(',');
    for (const p of parts) {
      const trimmed: string = p.trim();
      if (trimmed.length > 0) {
        return trimmed;
      }
    }
    return '';
  }

  build() {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        if (this.selectionMode) {
          Row() {
            if (this.isSelected) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(11)
                .fontColor([Color.White])
                .fontWeight(FontWeight.Bold)
            }
          }
          .width(20)
          .height(20)
          .justifyContent(FlexAlign.Center)
          .borderRadius(10)
          .backgroundColor(this.isSelected ? $r('app.color.accent_color') : Color.Transparent)
          .border({ width: 1.5, color: $r('app.color.accent_color') })
          .animation({ curve: curves.springMotion(0.32, 0.78) })
          .transition(
            TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut })
              .combine(TransitionEffect.scale({ x: 0.6, y: 0.6 }))
          )
        }

        Text(this.torrent.name)
          .layoutWeight(1)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        TorrentBadge({ torrent: this.torrent })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.torrent.category.length > 0 || this.getFirstTag().length > 0) {
        Row({ space: 6 }) {
          if (this.torrent.category.length > 0) {
            Text(this.torrent.category)
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.getFirstTag().length > 0) {
            Text(`#${this.getFirstTag()}`)
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor($r('app.color.dashboard_surface_soft'))
              .borderRadius(999)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
      }

      ProgressBar({ progress: this.torrent.progress, barHeight: 6, paused: this.torrent.isPaused() })

      Row({ space: 10 }) {
        Text(`${this.getProgressPercent().toFixed(0)}%`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.torrent.isCompleted() ? $r('app.color.success_color') : $r('app.color.accent_color'))

        Text(`↓ ${FormatUtils.formatSpeed(this.torrent.dlspeed)}`)
          .fontSize(12)
          .fontWeight(this.torrent.dlspeed > 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.torrent.dlspeed > 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))

        Text(`↑ ${FormatUtils.formatSpeed(this.torrent.upspeed)}`)
          .fontSize(12)
          .fontColor(this.torrent.upspeed > 0 ? $r('app.color.upload_color') : $r('app.color.text_hint'))

        Text(this.getEtaOrSizeText())
          .fontSize(11)
          .fontColor($r('app.color.text_hint'))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius(20)
    .backgroundColor(this.isSelected ? $r('app.color.download_selected_bg') : $r('app.color.card_background'))
    .border({
      width: this.isSelected ? 1.5 : 1,
      color: this.isSelected ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
    })
    .shadow({
      radius: this.isSelected ? 14 : 10,
      color: this.isSelected ? '#240A59F7' : $r('app.color.dashboard_shadow'),
      offsetY: 4
    })
    .animation({ duration: 200, curve: Curve.FastOutSlowIn })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: this.isPressed ? hdsEffect.PointLightSourceType.SOFT : hdsEffect.PointLightSourceType.NONE,
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
        })
        .buildEffect()
    )
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.isPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isPressed = false;
      }
    })
    .onClick(() => {
      if (this.selectionMode) {
        if (this.onToggleSelect) {
          this.onToggleSelect(this.torrent.hash);
        }
        return;
      }
      if (this.onItemClick) {
        this.onItemClick(this.torrent.hash);
      }
    })
  }

  private getEtaOrSizeText(): string {
    if (this.torrent.isDownloading() && this.torrent.eta > 0 && this.torrent.eta < 8640000) {
      return '剩余 ' + FormatUtils.formatEta(this.torrent.eta);
    }
    return FormatUtils.formatFileSize(this.torrent.size);
  }

  private getProgressPercent(): number {
    const percent: number = this.torrent.progress * 100;
    if (percent <= 0) {
      return 0;
    }
    if (percent >= 100) {
      return 100;
    }
    return percent;
  }
}

@Component
export struct TorrentBadge {
  @Prop torrent: TorrentInfo = new TorrentInfo();
  @State pulseOn: boolean = false;

  aboutToAppear(): void {
    this.pulseOn = true;
  }

  build() {
    Row({ space: 5 }) {
      if (this.torrent.isPaused()) {
        Image($r('app.media.tp_paused')).width(6).height(6)
      } else if (this.torrent.isDownloading()) {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor($r('app.color.accent_color'))
          .scale({ x: this.pulseOn ? 1.25 : 0.85, y: this.pulseOn ? 1.25 : 0.85 })
          .opacity(this.pulseOn ? 1 : 0.45)
          .animation({
            duration: 1200,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
      } else if (this.torrent.isCompleted()) {
        Image($r('app.media.tp_seeding')).width(6).height(6)
      } else {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.getStateTextColor())
      }
      Text(this.torrent.getStateLabel())
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getStateTextColor())
    }
    .height(22)
    .padding({ left: 9, right: 9 })
    .borderRadius(99)
    .backgroundColor(this.getStateBackgroundColor())
  }

  private getStateBackgroundColor(): ResourceStr {
    if (this.torrent.isDownloading()) {
      return $r('app.color.dashboard_surface_info');
    }
    if (this.torrent.isPaused()) {
      return $r('app.color.dashboard_surface_warning');
    }
    if (this.torrent.isCompleted()) {
      return $r('app.color.dashboard_surface_success');
    }
    if (this.torrent.state === 'error' || this.torrent.state === 'missingFiles') {
      return $r('app.color.dashboard_surface_danger');
    }
    return $r('app.color.dashboard_surface_muted');
  }

  private getStateTextColor(): ResourceStr {
    if (this.torrent.isDownloading()) {
      return $r('app.color.accent_color');
    }
    if (this.torrent.isPaused()) {
      return $r('app.color.download_pause_fg');
    }
    if (this.torrent.isCompleted()) {
      return $r('app.color.success_color');
    }
    if (this.torrent.state === 'error' || this.torrent.state === 'missingFiles') {
      return $r('app.color.error_color');
    }
    return $r('app.color.text_secondary');
  }
}
