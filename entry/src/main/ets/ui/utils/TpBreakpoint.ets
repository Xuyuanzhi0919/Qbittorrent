export class TpBreakpoint {
  static readonly SM: string = 'sm';
  static readonly MD: string = 'md';
  static readonly LG: string = 'lg';

  static readonly MD_MIN_VP: number = 600;
  static readonly LG_MIN_VP: number = 840;

  static resolve(widthVp: number): string {
    if (widthVp !== widthVp || widthVp < TpBreakpoint.MD_MIN_VP) {
      return TpBreakpoint.SM;
    }
    if (widthVp < TpBreakpoint.LG_MIN_VP) {
      return TpBreakpoint.MD;
    }
    return TpBreakpoint.LG;
  }

  static isWide(breakpoint: string): boolean {
    return breakpoint === TpBreakpoint.MD || breakpoint === TpBreakpoint.LG;
  }

  static isTabletRail(breakpoint: string): boolean {
    return breakpoint === TpBreakpoint.MD || breakpoint === TpBreakpoint.LG;
  }

  static resolveGridColumns(breakpoint: string, smCols: number, mdCols: number, lgCols: number): number {
    if (breakpoint === TpBreakpoint.LG) {
      return lgCols;
    }
    if (breakpoint === TpBreakpoint.MD) {
      return mdCols;
    }
    return smCols;
  }
}
