import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { TorrentInfo } from '../model/TorrentInfo';
import { MediaDisplayUnit, ParsedMediaMeta, TmdbMetadata } from '../model/MediaInfo';
import { MediaTitleParser } from '../common/utils/MediaTitleParser';
import { FormatUtils } from '../common/utils/FormatUtils';
import { LiveTorrentIndex } from '../common/utils/LazyListDataSource';
import { TmdbService } from '../service/TmdbService';
import { ProgressBar } from './ProgressBar';
import { TpHaptics } from '../ui';

@Component
export struct MediaSeriesGroupCard {
  @Prop unit: MediaDisplayUnit = new MediaDisplayUnit();
  @Prop posterUrl: string = '';
  @Prop tmdbTitle: string = '';
  @Prop tmdbRating: number = 0;
  @Prop activeDetailHash: string = '';
  @Consume('liveTorrentsTick') liveTick: number;
  @Consume('tmdbVersionTick') tmdbTick: number;
  @Consume('listSelectionMode') selectionMode: boolean;
  @Consume('listSelectedHashes') selectedHashes: string[];
  @State expanded: boolean = false;
  onOpenEpisode?: (hash: string) => void;
  onToggleSelectEpisode?: (hash: string) => void;
  onToggleGroupPause?: (hashes: string[], shouldResume: boolean) => void;
  onManualMatchPoster?: () => void;

  @Builder
  groupContextMenu() {
    Menu() {
      MenuItem({ content: '手动匹配剧集海报' })
        .onClick(() => {
          if (this.onManualMatchPoster) {
            this.onManualMatchPoster();
          }
        })
      MenuItem({ content: this.unit.allPaused ? '继续全部剧集' : '暂停全部剧集' })
        .onClick(() => {
          if (this.onToggleGroupPause) {
            this.onToggleGroupPause(this.unit.getHashes(), this.unit.allPaused);
          }
        })
    }
  }

  private resolveLiveTmdbMeta(): TmdbMetadata | null {
    if (this.tmdbTick < 0) {
      return null;
    }
    const tmdb: TmdbService = TmdbService.getInstance();
    const primary: TmdbMetadata | null = tmdb.getCachedMeta(this.unit.primaryMeta.getTmdbCacheKey());
    if (primary !== null) {
      return primary;
    }
    if (this.unit.torrents.length > 0) {
      return tmdb.getCachedMeta(`manual:${this.unit.torrents[0].hash}`);
    }
    return null;
  }

  private resolvePosterUrl(): string {
    const liveUrl: string = TmdbService.getInstance().buildPosterUrl(this.resolveLiveTmdbMeta());
    if (liveUrl.trim().length > 0) {
      return liveUrl;
    }
    return this.posterUrl;
  }

  private resolveTmdbRating(): number {
    const meta: TmdbMetadata | null = this.resolveLiveTmdbMeta();
    if (meta !== null && meta.voteAverage > 0) {
      return meta.voteAverage;
    }
    return this.tmdbRating;
  }

  private hasPosterBackdrop(): boolean {
    return this.resolvePosterUrl().trim().length > 0;
  }

  private getLiveTorrent(fallback: TorrentInfo): TorrentInfo {
    if (this.liveTick < 0) {
      return fallback;
    }
    return LiveTorrentIndex.get(fallback.hash, fallback);
  }

  private getDisplayTitle(): string {
    const liveMeta: TmdbMetadata | null = this.resolveLiveTmdbMeta();
    if (liveMeta !== null && liveMeta.title.trim().length > 0) {
      return liveMeta.title.trim();
    }
    if (this.tmdbTitle.trim().length > 0) {
      return this.tmdbTitle.trim();
    }
    return this.unit.primaryMeta.cleanTitle.length > 0
      ? this.unit.primaryMeta.cleanTitle
      : '剧集合集';
  }

  private getCoverGradient(): [ResourceColor, number][] {
    if (this.unit.primaryMeta.kind === 'anime') {
      return [['#9D174D', 0], ['#F97316', 1]];
    }
    return [['#0F766E', 0], ['#0EA5E9', 1]];
  }

  private getSelectedCountInGroup(): number {
    let count: number = 0;
    for (let i: number = 0; i < this.unit.torrents.length; i++) {
      if (this.selectedHashes.includes(this.unit.torrents[i].hash)) {
        count += 1;
      }
    }
    return count;
  }

  private getEpisodeShortLabel(t: TorrentInfo, idx: number): string {
    const m: ParsedMediaMeta = MediaTitleParser.parse(t.name);
    const badge: string = m.getEpisodeBadge();
    if (badge.length > 0) {
      return badge;
    }
    return `#${idx + 1}`;
  }

  private getEpisodeSpecText(t: TorrentInfo): string {
    const m: ParsedMediaMeta = MediaTitleParser.parse(t.name);
    const parts: string[] = [];
    if (m.resolution.length > 0) {
      parts.push(m.resolution);
    }
    if (m.hdrTag.length > 0) {
      parts.push(m.hdrTag);
    }
    if (m.subtitleTag.length > 0) {
      parts.push(m.subtitleTag);
    }
    return parts.join(' · ');
  }

  @Builder
  posterBackdrop() {
    if (this.hasPosterBackdrop()) {
      Stack() {
        Image(this.resolvePosterUrl())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .scale({ x: 1.14, y: 1.14 })
          .blur(24)
          .saturate(1.28)

        Row()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 90,
            colors: [['#5C0B1220', 0], ['#A60B1220', 0.42], ['#D20A101D', 1]]
          })

        Row()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [['#22FFFFFF', 0], ['#05FFFFFF', 0.3], ['#00FFFFFF', 0.65]]
          })
      }
      .width('100%')
      .height('100%')
      .clip(true)
    }
  }

  build() {
    Column({ space: 0 }) {
        // Main Header Row
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.BottomStart }) {
            if (this.hasPosterBackdrop()) {
              Image(this.resolvePosterUrl())
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Cover)
                .borderRadius(12)
            } else {
              Column({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.play_fill'))
                  .fontSize(20)
                  .fontColor(['#E6FFFFFF'])
                Text(this.unit.primaryMeta.kind === 'anime' ? '番剧' : '剧集')
                  .fontSize(9)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#CCFFFFFF')
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .linearGradient({ angle: 145, colors: this.getCoverGradient() })
              .borderRadius(12)
            }

            if (this.resolveTmdbRating() > 0) {
              Text(`★ ${this.resolveTmdbRating().toFixed(1)}`)
                .fontSize(9)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FDE047')
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                .backgroundColor('#C40B1220')
                .borderRadius(6)
                .margin({ left: 4, bottom: 4 })
            } else {
              Text(`${this.unit.torrents.length} 集`)
                .fontSize(9)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                .backgroundColor('#A80B1220')
                .borderRadius(6)
                .margin({ left: 4, bottom: 4 })
            }
          }
          .width(52)
          .height(74)
          .borderRadius(10)
          .clip(true)
          .backgroundColor(this.hasPosterBackdrop() ? '#33000000' : $r('app.color.dashboard_surface_soft'))
          .border({ width: this.hasPosterBackdrop() ? 1 : 0, color: '#4DFFFFFF' })
          .shadow(this.hasPosterBackdrop()
            ? { radius: 14, color: '#66000000', offsetY: 5 }
            : { radius: 0, color: Color.Transparent })

          Column({ space: 6 }) {
            Row({ space: 6 }) {
              Text(this.getDisplayTitle())
                .layoutWeight(1)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.hasPosterBackdrop() ? Color.White : $r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Row({ space: 4 }) {
                Text(this.expanded ? '收起' : '展开')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hasPosterBackdrop() ? Color.White : $r('app.color.accent_color'))
                SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                  .fontSize(12)
                  .fontColor([this.hasPosterBackdrop() ? Color.White : $r('app.color.accent_color')])
              }
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.hasPosterBackdrop() ? '#2BFFFFFF' : $r('app.color.dashboard_surface_info'))
              .border({ width: this.hasPosterBackdrop() ? 0.6 : 0, color: '#45FFFFFF' })
              .borderRadius(999)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 6 }) {
              Text(this.unit.primaryMeta.getSeasonLabel())
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop() ? '#4D38BDF8' : $r('app.color.accent_color'))
                .border({ width: this.hasPosterBackdrop() ? 0.6 : 0, color: '#6638BDF8' })
                .borderRadius(6)

              Text(`已完成 ${this.unit.completedCount}/${this.unit.torrents.length} 集`)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.hasPosterBackdrop()
                  ? (this.unit.completedCount === this.unit.torrents.length ? '#86EFAC' : '#E2E8F0')
                  : (this.unit.completedCount === this.unit.torrents.length ? $r('app.color.success_color') : $r('app.color.text_secondary')))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop()
                  ? '#24FFFFFF'
                  : (this.unit.completedCount === this.unit.torrents.length ? $r('app.color.dashboard_surface_success') : $r('app.color.dashboard_surface_soft')))
                .border({ width: this.hasPosterBackdrop() ? 0.5 : 0, color: '#33FFFFFF' })
                .borderRadius(6)

              if (this.unit.primaryMeta.resolution.length > 0) {
                Text(this.unit.primaryMeta.resolution)
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.hasPosterBackdrop()
                    ? (this.unit.primaryMeta.resolution === '4K' ? '#FDE047' : '#F1F5F9')
                    : (this.unit.primaryMeta.resolution === '4K' ? $r('app.color.warning_color') : $r('app.color.accent_color')))
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor(this.hasPosterBackdrop()
                    ? (this.unit.primaryMeta.resolution === '4K' ? '#38F59E0B' : '#24FFFFFF')
                    : (this.unit.primaryMeta.resolution === '4K' ? $r('app.color.dashboard_surface_warning') : $r('app.color.dashboard_surface_info')))
                  .borderRadius(6)
              }

              if (this.selectionMode && this.getSelectedCountInGroup() > 0) {
                Text(`已选 ${this.getSelectedCountInGroup()}`)
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.hasPosterBackdrop() ? '#7DD3FC' : $r('app.color.accent_color'))
              }
            }
            .width('100%')

            if (this.hasPosterBackdrop()) {
              Stack({ alignContent: Alignment.Start }) {
                Row()
                  .width('100%')
                  .height(5)
                  .borderRadius(999)
                  .backgroundColor('#33FFFFFF')
                Row()
                  .width(`${Math.min(100, Math.max(0, Math.round(this.unit.avgProgress * 100)))}%`)
                  .height(5)
                  .borderRadius(999)
                  .backgroundColor(this.unit.completedCount === this.unit.torrents.length
                    ? '#4ADE80'
                    : (this.unit.allPaused ? '#94A3B8' : '#38BDF8'))
              }
              .width('100%')
              .height(5)
            } else {
              ProgressBar({
                progress: this.unit.avgProgress,
                barHeight: 5,
                paused: this.unit.allPaused
              })
            }

            Row({ space: 8 }) {
              Text(`${Math.round(this.unit.avgProgress * 100)}%`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.hasPosterBackdrop()
                  ? (this.unit.completedCount === this.unit.torrents.length ? '#86EFAC' : '#7DD3FC')
                  : (this.unit.completedCount === this.unit.torrents.length ? $r('app.color.success_color') : $r('app.color.accent_color')))

              Text(`↓ ${FormatUtils.formatSpeed(this.unit.totalDlSpeed)}`)
                .fontSize(11)
                .fontWeight(this.unit.totalDlSpeed > 0 ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.hasPosterBackdrop()
                  ? (this.unit.totalDlSpeed > 0 ? Color.White : '#CBD5E1')
                  : (this.unit.totalDlSpeed > 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary')))

              Text(`↑ ${FormatUtils.formatSpeed(this.unit.totalUpSpeed)}`)
                .fontSize(11)
                .fontColor(this.hasPosterBackdrop()
                  ? (this.unit.totalUpSpeed > 0 ? '#86EFAC' : '#94A3B8')
                  : (this.unit.totalUpSpeed > 0 ? $r('app.color.upload_color') : $r('app.color.text_hint')))

              Text(FormatUtils.formatFileSize(this.unit.totalSize))
                .fontSize(10)
                .fontColor(this.hasPosterBackdrop() ? '#CBD5E1' : $r('app.color.text_hint'))
                .layoutWeight(1)
                .textAlign(TextAlign.End)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 12, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          TpHaptics.light();
          this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.84) }, () => {
            this.expanded = !this.expanded;
          });
        })
        .bindContextMenu(this.groupContextMenu(), ResponseType.LongPress)

        // Expanded Episodes List
        if (this.expanded) {
          Column({ space: 8 }) {
            Divider().color(this.hasPosterBackdrop() ? '#26FFFFFF' : $r('app.color.dashboard_border_soft'))

            ForEach(this.unit.torrents, (episode: TorrentInfo, idx?: number) => {
              Row({ space: 10 }) {
                if (this.selectionMode) {
                  Row() {
                    if (this.selectedHashes.includes(episode.hash)) {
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
                  .backgroundColor(this.selectedHashes.includes(episode.hash)
                    ? $r('app.color.accent_color')
                    : (this.hasPosterBackdrop() ? '#24FFFFFF' : Color.Transparent))
                  .border({ width: 1.5, color: this.hasPosterBackdrop() ? '#CCFFFFFF' : $r('app.color.accent_color') })
                }

                Text(this.getEpisodeShortLabel(episode, idx ?? 0))
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.hasPosterBackdrop() ? '#7DD3FC' : $r('app.color.accent_color'))
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .backgroundColor(this.hasPosterBackdrop() ? '#2938BDF8' : $r('app.color.dashboard_surface_info'))
                  .borderRadius(8)

                Column({ space: 2 }) {
                  Text(this.getEpisodeSpecText(episode).length > 0
                    ? `${this.getEpisodeSpecText(episode)} · ${FormatUtils.formatFileSize(this.getLiveTorrent(episode).size)}`
                    : FormatUtils.formatFileSize(this.getLiveTorrent(episode).size))
                    .fontSize(11)
                    .fontColor(this.hasPosterBackdrop() ? Color.White : $r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(`${Math.round(this.getLiveTorrent(episode).progress * 100)}% · ↓ ${FormatUtils.formatSpeed(this.getLiveTorrent(episode).dlspeed)} · ${this.getLiveTorrent(episode).getStateLabel()}`)
                    .fontSize(10)
                    .fontColor(this.hasPosterBackdrop() ? '#CBD5E1' : $r('app.color.text_hint'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(12)
                  .fontColor([this.hasPosterBackdrop() ? '#94A3B8' : $r('app.color.text_hint')])
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor(this.hasPosterBackdrop()
                ? (this.activeDetailHash === episode.hash ? '#3338BDF8' : '#1EFFFFFF')
                : (this.activeDetailHash === episode.hash ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft')))
              .border({
                width: this.activeDetailHash === episode.hash ? 1 : (this.hasPosterBackdrop() ? 0.5 : 0),
                color: this.activeDetailHash === episode.hash
                  ? (this.hasPosterBackdrop() ? '#7DD3FC' : $r('app.color.accent_color'))
                  : '#26FFFFFF'
              })
              .onClick(() => {
                if (this.selectionMode) {
                  if (this.onToggleSelectEpisode) {
                    this.onToggleSelectEpisode(episode.hash);
                  }
                  return;
                }
                if (this.onOpenEpisode) {
                  this.onOpenEpisode(episode.hash);
                }
              })
            }, (episode: TorrentInfo) => `${episode.hash}_${episode.state}_${Math.round(episode.progress * 100)}_${episode.dlspeed}`)

            // Group Quick Control Row
            Row({ space: 8 }) {
              Row({ space: 5 }) {
                SymbolGlyph(this.unit.allPaused ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
                  .fontSize(12)
                  .fontColor([this.hasPosterBackdrop() ? Color.White : $r('app.color.accent_color')])
                Text(this.unit.allPaused ? '继续全部剧集' : '暂停全部剧集')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hasPosterBackdrop() ? Color.White : $r('app.color.accent_color'))
              }
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.hasPosterBackdrop() ? '#2BFFFFFF' : $r('app.color.dashboard_surface_info'))
              .border({ width: this.hasPosterBackdrop() ? 0.6 : 0, color: '#45FFFFFF' })
              .borderRadius(999)
              .onClick(() => {
                TpHaptics.light();
                if (this.onToggleGroupPause) {
                  this.onToggleGroupPause(this.unit.getHashes(), this.unit.allPaused);
                }
              })

              Blank()

              Text(`共 ${this.unit.torrents.length} 集`)
                .fontSize(11)
                .fontColor(this.hasPosterBackdrop() ? '#CBD5E1' : $r('app.color.text_hint'))
            }
            .width('100%')
            .padding({ top: 2 })
          }
          .width('100%')
          .padding({ left: 12, right: 12, bottom: 12 })
        }
    }
    .width('100%')
    .borderRadius(20)
    .clip(true)
    .backgroundColor(this.hasPosterBackdrop() ? '#0F172A' : $r('app.color.card_background'))
    .background(this.posterBackdrop())
    .border({
      width: 1,
      color: this.hasPosterBackdrop() ? '#40FFFFFF' : $r('app.color.dashboard_border')
    })
    .shadow({
      radius: this.hasPosterBackdrop() ? 18 : 10,
      color: this.hasPosterBackdrop() ? '#38000000' : $r('app.color.dashboard_shadow'),
      offsetY: this.hasPosterBackdrop() ? 6 : 4
    })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }
}
