import { curves } from '@kit.ArkUI';

export class TpRadius {
  static readonly SM: number = 10;
  static readonly INPUT: number = 14;
  static readonly CARD_SM: number = 18;
  static readonly CARD: number = 22;
  static readonly CARD_LG: number = 24;
  static readonly MODAL: number = 28;
  static readonly PILL: number = 999;
}

export class TpSpace {
  static readonly XXS: number = 4;
  static readonly XS: number = 6;
  static readonly SM: number = 10;
  static readonly MD: number = 14;
  static readonly LG: number = 18;
  static readonly XL: number = 22;
  static readonly PAGE_H: number = 16;
}

export class TpMotion {
  static springEntrance(response: number = 0.38, damping: number = 0.84): ICurve {
    return curves.springMotion(response, damping);
  }

  static springSnappy(): ICurve {
    return curves.springMotion(0.32, 0.82);
  }

  static springModal(): ICurve {
    return curves.springMotion(0.36, 0.86);
  }
}

export class TpLayoutMath {
  static clampIndex(index: number, count: number): number {
    if (count <= 0) {
      return 0;
    }
    if (index < 0) {
      return 0;
    }
    if (index >= count) {
      return count - 1;
    }
    return index;
  }

  static computeSegmentItemWidth(containerWidth: number, count: number, padding: number = 4): number {
    if (containerWidth <= padding * 2 || count <= 0) {
      return 0;
    }
    return (containerWidth - padding * 2) / count;
  }

  static computeSegmentOffset(containerWidth: number, count: number, activeIndex: number, padding: number = 4): number {
    const itemWidth: number = TpLayoutMath.computeSegmentItemWidth(containerWidth, count, padding);
    if (itemWidth <= 0) {
      return 0;
    }
    const safeIndex: number = TpLayoutMath.clampIndex(activeIndex, count);
    return safeIndex * itemWidth;
  }
}
