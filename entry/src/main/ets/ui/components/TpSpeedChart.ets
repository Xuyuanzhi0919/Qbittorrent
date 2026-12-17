import { FormatUtils } from '../../common/utils/FormatUtils';
import { TpChartMath } from '../utils/TpChartMath';

@Component
export struct TpSpeedChart {
  @Prop @Watch('redraw') dlSamples: number[] = [];
  @Prop @Watch('redraw') ulSamples: number[] = [];
  @Prop chartHeight: number = 104;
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

    const padTop: number = 10;
    const padBottom: number = 8;
    const usableH: number = Math.max(10, h - padTop - padBottom);

    // Subtle horizontal guide lines
    this.ctx.strokeStyle = this.darkMode ? 'rgba(255,255,255,0.08)' : 'rgba(15,23,42,0.07)';
    this.ctx.lineWidth = 1;
    for (let i: number = 0; i <= 2; i++) {
      const y: number = padTop + (usableH * i) / 2;
      this.ctx.beginPath();
      this.ctx.moveTo(0, y);
      this.ctx.lineTo(w, y);
      this.ctx.stroke();
    }

    const dlPeak: number = TpChartMath.computePeak(this.dlSamples);
    const ulPeak: number = TpChartMath.computePeak(this.ulSamples);
    const maxVal: number = Math.max(1024, dlPeak, ulPeak) * 1.15;

    const ulStroke: string = this.darkMode ? '#4ADE80' : '#16A34A';
    const ulFillTop: string = this.darkMode ? 'rgba(74,222,128,0.22)' : 'rgba(22,163,74,0.18)';
    const ulFillBottom: string = this.darkMode ? 'rgba(74,222,128,0.0)' : 'rgba(22,163,74,0.0)';
    const dlStroke: string = this.darkMode ? '#60A5FA' : '#0A59F7';
    const dlFillTop: string = this.darkMode ? 'rgba(96,165,250,0.26)' : 'rgba(10,89,247,0.22)';
    const dlFillBottom: string = this.darkMode ? 'rgba(96,165,250,0.0)' : 'rgba(10,89,247,0.0)';

    this.drawSeries(this.ulSamples, maxVal, w, padTop, usableH, ulStroke, ulFillTop, ulFillBottom);
    this.drawSeries(this.dlSamples, maxVal, w, padTop, usableH, dlStroke, dlFillTop, dlFillBottom);
  }

  private drawSeries(
    samples: number[],
    maxVal: number,
    w: number,
    padTop: number,
    usableH: number,
    strokeColor: string,
    fillTop: string,
    fillBottom: string
  ): void {
    const count: number = samples.length;
    if (count < 2) {
      return;
    }
    const stepX: number = w / (count - 1);
    const baseLineY: number = padTop + usableH;

    // Area fill
    this.ctx.beginPath();
    for (let i: number = 0; i < count; i++) {
      const x: number = i * stepX;
      const ratio: number = Math.min(1, Math.max(0, samples[i] / maxVal));
      const y: number = baseLineY - ratio * usableH;
      if (i === 0) {
        this.ctx.moveTo(x, y);
      } else {
        const prevX: number = (i - 1) * stepX;
        const prevRatio: number = Math.min(1, Math.max(0, samples[i - 1] / maxVal));
        const prevY: number = baseLineY - prevRatio * usableH;
        const midX: number = (prevX + x) / 2;
        this.ctx.quadraticCurveTo(prevX, prevY, midX, (prevY + y) / 2);
        if (i === count - 1) {
          this.ctx.quadraticCurveTo(x, y, x, y);
        }
      }
    }
    this.ctx.lineTo(w, baseLineY);
    this.ctx.lineTo(0, baseLineY);
    this.ctx.closePath();

    const grad: CanvasGradient = this.ctx.createLinearGradient(0, padTop, 0, baseLineY);
    grad.addColorStop(0.0, fillTop);
    grad.addColorStop(1.0, fillBottom);
    this.ctx.fillStyle = grad;
    this.ctx.fill();

    // Smooth line stroke
    this.ctx.beginPath();
    for (let i: number = 0; i < count; i++) {
      const x: number = i * stepX;
      const ratio: number = Math.min(1, Math.max(0, samples[i] / maxVal));
      const y: number = baseLineY - ratio * usableH;
      if (i === 0) {
        this.ctx.moveTo(x, y);
      } else {
        const prevX: number = (i - 1) * stepX;
        const prevRatio: number = Math.min(1, Math.max(0, samples[i - 1] / maxVal));
        const prevY: number = baseLineY - prevRatio * usableH;
        const midX: number = (prevX + x) / 2;
        this.ctx.quadraticCurveTo(prevX, prevY, midX, (prevY + y) / 2);
        if (i === count - 1) {
          this.ctx.quadraticCurveTo(x, y, x, y);
        }
      }
    }
    this.ctx.strokeStyle = strokeColor;
    this.ctx.lineWidth = 2;
    this.ctx.stroke();

    // Latest point dot
    const lastRatio: number = Math.min(1, Math.max(0, samples[count - 1] / maxVal));
    const lastY: number = baseLineY - lastRatio * usableH;
    this.ctx.beginPath();
    this.ctx.arc(w - 3, lastY, 3, 0, Math.PI * 2);
    this.ctx.fillStyle = strokeColor;
    this.ctx.fill();
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Row({ space: 5 }) {
          Row().width(7).height(7).borderRadius(3.5).backgroundColor($r('app.color.download_color'))
          Text(`下载峰值 ${FormatUtils.formatSpeed(TpChartMath.computePeak(this.dlSamples))}`)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
        }

        Row({ space: 5 }) {
          Row().width(7).height(7).borderRadius(3.5).backgroundColor($r('app.color.upload_color'))
          Text(`上传峰值 ${FormatUtils.formatSpeed(TpChartMath.computePeak(this.ulSamples))}`)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
        }

        Blank()

        Text(`${this.dlSamples.length} 点`)
          .fontSize(10)
          .fontColor($r('app.color.text_hint'))
      }
      .width('100%')

      Canvas(this.ctx)
        .width('100%')
        .height(this.chartHeight)
        .onReady(() => {
          this.canvasReady = true;
          this.redraw();
        })
    }
    .width('100%')
  }
}
