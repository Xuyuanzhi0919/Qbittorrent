import { TpChartMath, PieceSummary } from '../utils/TpChartMath';

@Component
export struct TpPieceHeatmap {
  @Prop @Watch('redraw') pieceStates: number[] = [];
  @Prop barHeight: number = 14;
  @StorageProp('darkMode') @Watch('redraw') darkMode: boolean = false;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;

  private redraw(): void {
    if (!this.canvasReady) {
      return;
    }
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);

    const buckets: number[] = TpChartMath.bucketPieceStates(this.pieceStates, 72);
    if (buckets.length === 0) {
      this.ctx.fillStyle = this.darkMode ? 'rgba(255,255,255,0.08)' : 'rgba(15,23,42,0.08)';
      this.ctx.fillRect(0, 0, w, h);
      return;
    }

    const gap: number = 1.5;
    const totalGap: number = gap * (buckets.length - 1);
    const cellW: number = Math.max(1.5, (w - totalGap) / buckets.length);

    for (let i: number = 0; i < buckets.length; i++) {
      const state: number = buckets[i];
      if (state === 2) {
        this.ctx.fillStyle = this.darkMode ? '#4ADE80' : '#16A34A';
      } else if (state === 1) {
        this.ctx.fillStyle = this.darkMode ? '#60A5FA' : '#0A59F7';
      } else {
        this.ctx.fillStyle = this.darkMode ? 'rgba(255,255,255,0.14)' : 'rgba(15,23,42,0.10)';
      }
      const x: number = i * (cellW + gap);
      this.ctx.fillRect(x, 0, cellW, h);
    }
  }

  private getSummary(): PieceSummary {
    return TpChartMath.summarizePieces(this.pieceStates);
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text('分片健康热力带')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text(`${this.getSummary().downloaded}/${this.getSummary().total} 块 · ${this.getSummary().getCompletionPercent()}%`)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')

      Canvas(this.ctx)
        .width('100%')
        .height(this.barHeight)
        .borderRadius(7)
        .clip(true)
        .onReady(() => {
          this.canvasReady = true;
          this.redraw();
        })

      Row({ space: 12 }) {
        Row({ space: 4 }) {
          Row().width(7).height(7).borderRadius(2).backgroundColor($r('app.color.success_color'))
          Text(`已完成 ${this.getSummary().downloaded}`).fontSize(10).fontColor($r('app.color.text_hint'))
        }
        Row({ space: 4 }) {
          Row().width(7).height(7).borderRadius(2).backgroundColor($r('app.color.accent_color'))
          Text(`下载中 ${this.getSummary().downloading}`).fontSize(10).fontColor($r('app.color.text_hint'))
        }
        Row({ space: 4 }) {
          Row().width(7).height(7).borderRadius(2).backgroundColor($r('app.color.dashboard_progress_track'))
          Text(`未获取 ${this.getSummary().missing}`).fontSize(10).fontColor($r('app.color.text_hint'))
        }
      }
      .width('100%')
    }
    .width('100%')
  }
}
