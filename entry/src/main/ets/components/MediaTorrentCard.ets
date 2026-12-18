import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { TorrentInfo } from '../model/TorrentInfo';
import { ParsedMediaMeta, TmdbMetadata } from '../model/MediaInfo';
import { FormatUtils } from '../common/utils/FormatUtils';
import { LiveTorrentIndex } from '../common/utils/LazyListDataSource';
import { TmdbService } from '../service/TmdbService';
import { ProgressBar } from './ProgressBar';
import { TorrentBadge } from './TorrentListItem';

@Component
export struct MediaTorrentCard {
  @Prop torrent: TorrentInfo = new TorrentInfo();
  @Prop meta: ParsedMediaMeta = new ParsedMediaMeta();
  @Prop posterUrl: string = '';
  @Prop tmdbTitle: string = '';
  @Prop tmdbRating: number = 0;
  @Prop tmdbYear: string = '';
  @Consume('liveTorrentsTick') liveTick: number;
  @Consume('tmdbVersionTick') tmdbTick: number;
  @Consume('listSelectionMode') selectionMode: boolean;
  @Consume('listSelectedHashes') selectedHashes: string[];
  onItemClick?: (hash: string) => void;
  onToggleSelect?: (hash: string) => void;

  private resolveLiveTmdbMeta(): TmdbMetadata | null {
    if (this.tmdbTick < 0) {
      return null;
    }
    const tmdb: TmdbService = TmdbService.getInstance();
    const primary: TmdbMetadata | null = tmdb.getCachedMeta(this.meta.getTmdbCacheKey());
    if (primary !== null) {
      return primary;
    }
    if (this.torrent.hash.length > 0) {
      return tmdb.getCachedMeta(`manual:${this.torrent.hash}`);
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

  private isItemSelected(): boolean {
    return this.selectedHashes.includes(this.torrent.hash);
  }

  private getLiveTorrent(): TorrentInfo {
    if (this.liveTick < 0) {
      return this.torrent;
    }
    return LiveTorrentIndex.get(this.torrent.hash, this.torrent);
  }

  private getDisplayTitle(): string {
    const liveMeta: TmdbMetadata | null = this.resolveLiveTmdbMeta();
    if (liveMeta !== null && liveMeta.title.trim().length > 0) {
      return liveMeta.title.trim();
    }
    if (this.tmdbTitle.trim().length > 0) {
      return this.tmdbTitle.trim();
    }
    if (this.meta.cleanTitle.trim().length > 0) {
      return this.meta.cleanTitle.trim();
    }
    return this.getLiveTorrent().name;
  }

  private getDisplayYear(): string {
    const liveMeta: TmdbMetadata | null = this.resolveLiveTmdbMeta();
    if (liveMeta !== null && liveMeta.releaseYear.trim().length > 0) {
      return liveMeta.releaseYear.trim();
    }
    if (this.tmdbYear.trim().length > 0) {
      return this.tmdbYear.trim();
    }
    return this.meta.year > 0 ? `${this.meta.year}` : '';
  }

  private getKindLabel(): string {
    if (this.meta.kind === 'movie') {
      return '电影';
    }
    if (this.meta.kind === 'series') {
      return '剧集';
    }
    if (this.meta.kind === 'anime') {
      return '动漫';
    }
    return '文件';
  }

  private getCoverGradient(): [ResourceColor, number][] {
    if (this.meta.kind === 'movie') {
      return [['#1E3A8A', 0], ['#3B82F6', 1]];
    }
    if (this.meta.kind === 'series') {
      return [['#0F766E', 0], ['#0EA5E9', 1]];
    }
    if (this.meta.kind === 'anime') {
      return [['#9D174D', 0], ['#F97316', 1]];
    }
    return [['#334155', 0], ['#64748B', 1]];
  }

  private getCoverIcon(): Resource {
    if (this.meta.kind === 'other') {
      return $r('sys.symbol.doc_text');
    }
    return $r('sys.symbol.play_fill');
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

  private getEtaOrSizeText(t: TorrentInfo): string {
    if (t.isDownloading() && t.eta > 0 && t.eta < 8640000) {
      return `${FormatUtils.formatFileSize(t.size)} · 剩 ${FormatUtils.formatEta(t.eta)}`;
    }
    return FormatUtils.formatFileSize(t.size);
  }

  private isHighlightSpec(badge: string): boolean {
    return badge === '4K' || badge === 'DV' || badge === 'HDR10+';
  }

  private getGlassProgressColor(t: TorrentInfo): string {
    if (t.isCompleted() || t.progress >= 1) {
      return '#4ADE80';
    }
    if (t.isPaused()) {
      return '#94A3B8';
    }
    return '#38BDF8';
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

        // Horizontal left-to-right liquid glass scrim tailored for landscape cards
        Row()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 90,
            colors: this.isItemSelected()
              ? [['#660A2463', 0], ['#A60B1D47', 0.42], ['#CC09142B', 1]]
              : [['#5C0B1220', 0], ['#A30B1220', 0.42], ['#CC0A101D', 1]]
          })

        // Subtle top glass specular rim
        Row()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [['#22FFFFFF', 0], ['#05FFFFFF', 0.35], ['#00FFFFFF', 0.7]]
          })
      }
      .width('100%')
      .height('100%')
      .clip(true)
    }
  }

  build() {
    Row({ space: 12 }) {
        if (this.selectionMode) {
          Row() {
            if (this.isItemSelected()) {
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
          .backgroundColor(this.isItemSelected() ? $r('app.color.accent_color') : (this.hasPosterBackdrop() ? '#26FFFFFF' : Color.Transparent))
          .border({ width: 1.5, color: this.hasPosterBackdrop() ? '#CCFFFFFF' : $r('app.color.accent_color') })
          .animation({ curve: curves.springMotion(0.32, 0.78) })
        }

        // Sharp Floating Poster / Gradient Cover (2:3 ratio)
        Stack({ alignContent: Alignment.BottomStart }) {
          if (this.hasPosterBackdrop()) {
            Image(this.resolvePosterUrl())
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
              .borderRadius(12)
          } else {
            Column({ space: 4 }) {
              SymbolGlyph(this.getCoverIcon())
                .fontSize(20)
                .fontColor(['#E6FFFFFF'])
              Text(this.getKindLabel())
                .fontSize(9)
                .fontWeight(FontWeight.Bold)
                .fontColor('#CCFFFFFF')
                .letterSpacing(0.6)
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
          } else if (this.meta.resolution.length > 0) {
            Text(this.meta.resolution)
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
        .border({
          width: this.hasPosterBackdrop() ? 1 : 0,
          color: '#4DFFFFFF'
        })
        .shadow(this.hasPosterBackdrop()
          ? { radius: 14, color: '#66000000', offsetY: 5 }
          : { radius: 0, color: Color.Transparent })

        // Right Info Area
        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Text(this.getDisplayTitle())
              .layoutWeight(1)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.hasPosterBackdrop() ? Color.White : $r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.hasPosterBackdrop()) {
              Text(this.getLiveTorrent().getStateLabel())
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getLiveTorrent().isCompleted() ? '#86EFAC' : '#E0F2FE')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor('#2EFFFFFF')
                .border({ width: 0.6, color: '#45FFFFFF' })
                .borderRadius(999)
            } else {
              TorrentBadge({ torrent: this.getLiveTorrent() })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // Semantic badges row
          Row({ space: 5 }) {
            if (this.meta.getEpisodeBadge().length > 0) {
              Text(this.meta.getEpisodeBadge())
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop() ? '#4D38BDF8' : $r('app.color.accent_color'))
                .border({ width: this.hasPosterBackdrop() ? 0.6 : 0, color: '#6638BDF8' })
                .borderRadius(6)
            }

            if (this.getDisplayYear().length > 0) {
              Text(this.getDisplayYear())
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.hasPosterBackdrop() ? '#E2E8F0' : $r('app.color.text_secondary'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop() ? '#24FFFFFF' : $r('app.color.dashboard_surface_soft'))
                .border({ width: this.hasPosterBackdrop() ? 0.5 : 0, color: '#33FFFFFF' })
                .borderRadius(6)
            }

            ForEach(this.meta.getSpecBadges(), (badge: string) => {
              Text(badge)
                .fontSize(10)
                .fontWeight(this.isHighlightSpec(badge) ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.hasPosterBackdrop()
                  ? (this.isHighlightSpec(badge) ? '#FDE047' : '#F1F5F9')
                  : (this.isHighlightSpec(badge) ? $r('app.color.warning_color') : $r('app.color.accent_color')))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop()
                  ? (this.isHighlightSpec(badge) ? '#38F59E0B' : '#24FFFFFF')
                  : (this.isHighlightSpec(badge) ? $r('app.color.dashboard_surface_warning') : $r('app.color.dashboard_surface_info')))
                .border({
                  width: this.hasPosterBackdrop() ? 0.5 : 0,
                  color: this.isHighlightSpec(badge) ? '#66FDE047' : '#33FFFFFF'
                })
                .borderRadius(6)
            }, (badge: string) => badge)

            if (this.meta.getSpecBadges().length === 0 && this.getLiveTorrent().category.length > 0) {
              Text(this.getLiveTorrent().category)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.hasPosterBackdrop() ? '#F1F5F9' : $r('app.color.accent_color'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.hasPosterBackdrop() ? '#24FFFFFF' : $r('app.color.dashboard_surface_info'))
                .borderRadius(6)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width('100%')

          // Progress Bar (Frosted Liquid Track on Poster Backdrop vs Standard)
          if (this.hasPosterBackdrop()) {
            Stack({ alignContent: Alignment.Start }) {
              Row()
                .width('100%')
                .height(5)
                .borderRadius(999)
                .backgroundColor('#33FFFFFF')
              Row()
                .width(`${this.getProgressPercent(this.getLiveTorrent()).toFixed(1)}%`)
                .height(5)
                .borderRadius(999)
                .backgroundColor(this.getGlassProgressColor(this.getLiveTorrent()))
            }
            .width('100%')
            .height(5)
          } else {
            ProgressBar({
              progress: this.getLiveTorrent().progress,
              barHeight: 5,
              paused: this.getLiveTorrent().isPaused()
            })
          }

          Row({ space: 8 }) {
            Text(`${this.getProgressPercent(this.getLiveTorrent()).toFixed(0)}%`)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.hasPosterBackdrop()
                ? (this.getLiveTorrent().isCompleted() ? '#86EFAC' : '#7DD3FC')
                : (this.getLiveTorrent().isCompleted() ? $r('app.color.success_color') : $r('app.color.accent_color')))

            Text(`↓ ${FormatUtils.formatSpeed(this.getLiveTorrent().dlspeed)}`)
              .fontSize(11)
              .fontWeight(this.getLiveTorrent().dlspeed > 0 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.hasPosterBackdrop()
                ? (this.getLiveTorrent().dlspeed > 0 ? Color.White : '#CBD5E1')
                : (this.getLiveTorrent().dlspeed > 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary')))

            Text(`↑ ${FormatUtils.formatSpeed(this.getLiveTorrent().upspeed)}`)
              .fontSize(11)
              .fontColor(this.hasPosterBackdrop()
                ? (this.getLiveTorrent().upspeed > 0 ? '#86EFAC' : '#94A3B8')
                : (this.getLiveTorrent().upspeed > 0 ? $r('app.color.upload_color') : $r('app.color.text_hint')))

            Text(this.getEtaOrSizeText(this.getLiveTorrent()))
              .fontSize(10)
              .fontColor(this.hasPosterBackdrop() ? '#CBD5E1' : $r('app.color.text_hint'))
              .layoutWeight(1)
              .textAlign(TextAlign.End)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
        }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 12, right: 14, top: 11, bottom: 11 })
    .alignItems(VerticalAlign.Center)
    .borderRadius(20)
    .clip(true)
    .backgroundColor(this.hasPosterBackdrop()
      ? '#0F172A'
      : (this.isItemSelected() ? $r('app.color.download_selected_bg') : $r('app.color.card_background')))
    .background(this.posterBackdrop())
    .border({
      width: this.isItemSelected() ? 1.5 : 1,
      color: this.isItemSelected()
        ? $r('app.color.accent_color')
        : (this.hasPosterBackdrop() ? '#40FFFFFF' : $r('app.color.dashboard_border'))
    })
    .shadow({
      radius: this.hasPosterBackdrop() ? 18 : (this.isItemSelected() ? 14 : 10),
      color: this.hasPosterBackdrop()
        ? '#38000000'
        : (this.isItemSelected() ? '#240A59F7' : $r('app.color.dashboard_shadow')),
      offsetY: this.hasPosterBackdrop() ? 6 : 4
    })
    .animation({ duration: 240, curve: Curve.FastOutSlowIn })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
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
