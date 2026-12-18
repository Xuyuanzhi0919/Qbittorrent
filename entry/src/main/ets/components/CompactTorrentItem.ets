import { curves } from '@kit.ArkUI';
import { TorrentInfo } from '../model/TorrentInfo';
import { TrackerHealthHelper } from '../model/TrackerHealth';
import { FormatUtils } from '../common/utils/FormatUtils';
import { LiveTorrentIndex } from '../common/utils/LazyListDataSource';

/**
 * High-density 2-row compact torrent item designed for 300 ~ 2,000+ PT seeding lists.
 * Fits 8-10 items per mobile viewport with O(1) live data lookup.
 */
@Component
export struct CompactTorrentItem {
  @Prop torrent: TorrentInfo = new TorrentInfo();
  @Consume('liveTorrentsTick') liveTick: number;
  @Consume('listSelectionMode') selectionMode: boolean;
  @Consume('listSelectedHashes') selectedHashes: string[];
  onItemClick?: (hash: string) => void;
  onToggleSelect?: (hash: string) => void;

  private isItemSelected(): boolean {
    return this.selectedHashes.includes(this.torrent.hash);
  }

  private resolveLiveTorrent(): TorrentInfo {
    if (this.liveTick < 0) {
      return this.torrent;
    }
    return LiveTorrentIndex.get(this.torrent.hash, this.torrent);
  }

  private getTrackerTag(t: TorrentInfo): string {
    if (t.tracker.trim().length > 0 && TrackerHealthHelper.isRealTrackerUrl(t.tracker)) {
      return TrackerHealthHelper.extractTrackerDomain(t.tracker);
    }
    if (t.category.trim().length > 0) {
      return t.category.trim();
    }
    return '';
  }

  private getStatusText(t: TorrentInfo): string {
    if (t.isError()) {
      return t.state === 'missingFiles' ? '文件缺失' : '异常';
    }
    if (t.dlspeed > 0) {
      return `↓ ${FormatUtils.formatSpeed(t.dlspeed)}`;
    }
    if (t.upspeed > 0) {
      return `↑ ${FormatUtils.formatSpeed(t.upspeed)}`;
    }
    if (t.isPaused()) {
      return '已暂停';
    }
    if (t.isCompleted()) {
      return `保种 · ${t.ratio.toFixed(1)}`;
    }
    return t.getStateLabel();
  }

  private getStatusColor(t: TorrentInfo): ResourceColor {
    if (t.isError()) {
      return $r('app.color.error_color');
    }
    if (t.dlspeed > 0) {
      return $r('app.color.accent_color');
    }
    if (t.upspeed > 0) {
      return $r('app.color.success_color');
    }
    return $r('app.color.text_secondary');
  }

  private getBarColor(t: TorrentInfo): ResourceColor {
    if (t.isError()) {
      return $r('app.color.error_color');
    }
    if (t.isPaused()) {
      return $r('app.color.text_hint');
    }
    if (t.progress >= 1) {
      return $r('app.color.success_color');
    }
    return $r('app.color.accent_color');
  }

  private getProgressPercent(t: TorrentInfo): number {
    const pct: number = t.progress * 100;
    if (pct <= 0) {
      return 0;
    }
    if (pct >= 100) {
      return 100;
    }
    return pct;
  }

  build() {
    Column({ space: 6 }) {
      // Row 1: Selection indicator + Title + Tracker pill + Speed/Status
      Row({ space: 6 }) {
        if (this.selectionMode) {
          Row() {
            if (this.isItemSelected()) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(10)
                .fontColor([Color.White])
                .fontWeight(FontWeight.Bold)
            }
          }
          .width(18)
          .height(18)
          .justifyContent(FlexAlign.Center)
          .borderRadius(9)
          .backgroundColor(this.isItemSelected() ? $r('app.color.accent_color') : Color.Transparent)
          .border({ width: 1.5, color: $r('app.color.accent_color') })
          .animation({ curve: curves.springMotion(0.32, 0.78) })
        }

        Text(this.resolveLiveTorrent().name)
          .layoutWeight(1)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.getTrackerTag(this.resolveLiveTorrent()).length > 0) {
          Text(this.getTrackerTag(this.resolveLiveTorrent()))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor($r('app.color.dashboard_surface_soft'))
            .borderRadius(6)
            .maxLines(1)
            .constraintSize({ maxWidth: 86 })
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        Text(this.getStatusText(this.resolveLiveTorrent()))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.getStatusColor(this.resolveLiveTorrent()))
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Row 2: Slim progress track + Percent & Size
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(4)
            .borderRadius(2)
            .backgroundColor($r('app.color.dashboard_surface_soft'))
          Row()
            .width(`${this.getProgressPercent(this.resolveLiveTorrent()).toFixed(1)}%`)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.getBarColor(this.resolveLiveTorrent()))
        }
        .layoutWeight(1)
        .height(4)

        Text(`${this.getProgressPercent(this.resolveLiveTorrent()).toFixed(0)}% · ${FormatUtils.formatFileSize(this.resolveLiveTorrent().size)}`)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.isItemSelected() ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
    .border({
      width: 1,
      color: this.isItemSelected() ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
    })
    .borderRadius(14)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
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
}
