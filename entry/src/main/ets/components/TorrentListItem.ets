import { ProgressBar } from './ProgressBar';
import { TorrentInfo } from '../model/TorrentInfo';
import { FormatUtils } from '../common/utils/FormatUtils';

@Component
export struct TorrentListItem {
  @Prop torrent: TorrentInfo = new TorrentInfo();
  @Prop selectionMode: boolean = false;
  @Prop isSelected: boolean = false;
  onItemClick?: (hash: string) => void;
  onToggleSelect?: (hash: string) => void;

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        if (this.selectionMode) {
          Text(this.isSelected ? '✓' : '').fontSize(13).fontColor(Color.White)
            .width(18).height(18).textAlign(TextAlign.Center).borderRadius(9)
            .backgroundColor(this.isSelected ? $r('app.color.accent_color') : Color.Transparent)
            .border({ width: 1, color: $r('app.color.accent_color') })
        }
        Text(this.torrent.name).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        TorrentBadge({ torrent: this.torrent })
      }
      ProgressBar({ progress: this.torrent.progress, barHeight: 6, paused: this.torrent.isPaused() })
      Row({ space: 10 }) {
        Text(`${this.getProgressPercent().toFixed(0)}%`).fontSize(12).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.accent_color'))
        Text(`↓ ${FormatUtils.formatSpeed(this.torrent.dlspeed)}`).fontSize(12)
          .fontColor($r('app.color.text_secondary'))
        Text(`↑ ${FormatUtils.formatSpeed(this.torrent.upspeed)}`).fontSize(12).fontColor($r('app.color.text_hint'))
        Text(this.getEtaOrSizeText()).fontSize(11).fontColor($r('app.color.text_hint'))
          .layoutWeight(1).textAlign(TextAlign.End).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 }).borderRadius(18)
    .backgroundColor(this.isSelected ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
    .border({ width: 1, color: this.isSelected ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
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

  build() {
    Row({ space: 5 }) {
      if (this.torrent.isPaused()) {
        Image($r('app.media.tp_paused')).width(6).height(6)
      } else if (this.torrent.isDownloading()) {
        Image($r('app.media.tp_downloading')).width(6).height(6)
      } else if (this.torrent.isCompleted()) {
        Image($r('app.media.tp_seeding')).width(6).height(6)
      } else {
        Circle().width(6).height(6).fill(this.getStateTextColor())
      }
      Text(this.torrent.getStateLabel()).fontSize(11).fontColor(this.getStateTextColor())
    }
    .height(21).padding({ left: 9, right: 9 }).borderRadius(99).backgroundColor(this.getStateBackgroundColor())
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
