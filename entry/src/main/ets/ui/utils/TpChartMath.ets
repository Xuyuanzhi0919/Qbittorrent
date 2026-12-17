export class PieceSummary {
  total: number = 0;
  downloaded: number = 0;
  downloading: number = 0;
  missing: number = 0;

  getCompletionPercent(): number {
    if (this.total <= 0) {
      return 0;
    }
    return Math.round((this.downloaded / this.total) * 100);
  }
}

export class TpChartMath {
  static appendSample(history: number[], value: number, maxSamples: number = 48): number[] {
    const safeVal: number = (value !== value || value < 0) ? 0 : value;
    const next: number[] = history.slice(0);
    next.push(safeVal);
    if (next.length > maxSamples) {
      return next.slice(next.length - maxSamples);
    }
    return next;
  }

  static computePeak(samples: number[]): number {
    let peak: number = 0;
    for (const v of samples) {
      if (v > peak) {
        peak = v;
      }
    }
    return peak;
  }

  // Down-sample arbitrary pieceStates (0=missing, 1=downloading, 2=downloaded) into fixed buckets
  // Bucket state: 2 if all pieces downloaded, 1 if any downloading or partial downloaded, 0 if all missing
  static bucketPieceStates(states: number[], bucketCount: number = 64): number[] {
    if (states.length === 0 || bucketCount <= 0) {
      return [];
    }
    if (states.length <= bucketCount) {
      return states.slice(0);
    }
    const result: number[] = [];
    const step: number = states.length / bucketCount;
    for (let b: number = 0; b < bucketCount; b++) {
      const start: number = Math.floor(b * step);
      const end: number = Math.max(start + 1, Math.floor((b + 1) * step));
      let hasDownloading: boolean = false;
      let downloadedCount: number = 0;
      const span: number = Math.min(end, states.length) - start;
      for (let i: number = start; i < end && i < states.length; i++) {
        if (states[i] === 2) {
          downloadedCount += 1;
        } else if (states[i] === 1) {
          hasDownloading = true;
        }
      }
      if (downloadedCount === span && span > 0) {
        result.push(2);
      } else if (hasDownloading || downloadedCount > 0) {
        result.push(1);
      } else {
        result.push(0);
      }
    }
    return result;
  }

  static summarizePieces(states: number[]): PieceSummary {
    const summary: PieceSummary = new PieceSummary();
    summary.total = states.length;
    for (const s of states) {
      if (s === 2) {
        summary.downloaded += 1;
      } else if (s === 1) {
        summary.downloading += 1;
      } else {
        summary.missing += 1;
      }
    }
    return summary;
  }

  static isVideoFile(name: string): boolean {
    const lower: string = name.toLowerCase();
    const exts: string[] = ['.mkv', '.mp4', '.avi', '.mov', '.wmv', '.flv', '.ts', '.m2ts', '.rmvb', '.webm', '.mpg', '.mpeg', '.iso'];
    for (const ext of exts) {
      if (lower.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }

  static isSubtitleFile(name: string): boolean {
    const lower: string = name.toLowerCase();
    const exts: string[] = ['.srt', '.ass', '.ssa', '.vtt', '.sub', '.idx', '.sup'];
    for (const ext of exts) {
      if (lower.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }
}
