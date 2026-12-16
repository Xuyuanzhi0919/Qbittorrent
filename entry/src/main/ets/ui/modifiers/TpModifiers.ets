import { hdsEffect } from '@kit.UIDesignKit';
import { TpRadius } from '../tokens/TpTokens';

export class TpCardModifier implements AttributeModifier<CommonAttribute> {
  private readonly radius: number;
  private readonly useRimLight: boolean;
  private readonly elevated: boolean;

  constructor(radius: number = TpRadius.CARD, useRimLight: boolean = true, elevated: boolean = false) {
    this.radius = radius;
    this.useRimLight = useRimLight;
    this.elevated = elevated;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    instance
      .backgroundColor($r('app.color.card_background'))
      .borderRadius(this.radius)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .shadow({
        radius: this.elevated ? 24 : 14,
        color: $r('app.color.dashboard_shadow'),
        offsetX: 0,
        offsetY: this.elevated ? 8 : 4
      });
    if (this.useRimLight) {
      instance.visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({
            sourceType: hdsEffect.PointLightSourceType.NONE,
            illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
          })
          .buildEffect()
      );
    }
  }
}

export class TpPressModifier implements AttributeModifier<CommonAttribute> {
  private readonly scaleValue: number;

  constructor(scaleValue: number = 0.96) {
    this.scaleValue = scaleValue;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    instance.clickEffect({ level: ClickEffectLevel.LIGHT, scale: this.scaleValue });
  }
}

export class TpRimLightModifier implements AttributeModifier<CommonAttribute> {
  private readonly illuminated: hdsEffect.PointLightIlluminatedType;

  constructor(illuminated: hdsEffect.PointLightIlluminatedType = hdsEffect.PointLightIlluminatedType.BORDER) {
    this.illuminated = illuminated;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    instance.visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: hdsEffect.PointLightSourceType.NONE,
          illuminatedType: this.illuminated
        })
        .buildEffect()
    );
  }
}
