import { TpRadius } from '../tokens/TpTokens';
import { TpPressModifier } from '../modifiers/TpModifiers';
import { TpHaptics } from '../utils/TpHaptics';

@Component
export struct TpChip {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop icon: Resource | undefined = undefined;
  @Prop fontSize: number = 12;
  @Prop chipHeight: number = 32;
  @Prop horizontalPadding: number = 13;
  onTap: () => void = () => {};

  private pressMod: TpPressModifier = new TpPressModifier(0.95);

  build() {
    Row({ space: 5 }) {
      if (this.icon !== undefined) {
        SymbolGlyph(this.icon)
          .fontSize(this.fontSize + 1)
          .fontColor([this.selected ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary')])
      }
      Text(this.label)
        .fontSize(this.fontSize)
        .fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.selected ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
        .maxLines(1)
    }
    .height(this.chipHeight)
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .backgroundColor(this.selected ? $r('app.color.accent_color') : $r('app.color.card_background'))
    .borderRadius(TpRadius.PILL)
    .border({
      width: 1,
      color: this.selected ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
    })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .attributeModifier(this.pressMod)
    .onClick(() => {
      TpHaptics.light();
      this.onTap();
    })
  }
}

@Component
export struct TpBadge {
  @Prop label: string = '';
  @Prop textColor: ResourceColor = $r('app.color.accent_color');
  @Prop bgColor: ResourceColor = $r('app.color.dashboard_surface_info');
  @Prop fontSize: number = 11;

  build() {
    Text(this.label)
      .fontSize(this.fontSize)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.textColor)
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .backgroundColor(this.bgColor)
      .borderRadius(TpRadius.PILL)
      .maxLines(1)
  }
}
