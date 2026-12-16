import { TpPressModifier } from '../modifiers/TpModifiers';
import { TpRadius } from '../tokens/TpTokens';
import { TpHaptics } from '../utils/TpHaptics';

export { FloatingBottomSheet, CenterAlertDialog } from '../../components/ModalContainer';

@Component
export struct TpSheetHeader {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  onClose: () => void = () => {};

  private pressMod: TpPressModifier = new TpPressModifier(0.92);

  build() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row() {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(14)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(32)
      .height(32)
      .borderRadius(16)
      .backgroundColor($r('app.color.dashboard_surface_soft'))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .attributeModifier(this.pressMod)
      .accessibilityLevel('yes')
      .accessibilityText('关闭')
      .onClick(() => {
        TpHaptics.light();
        this.onClose();
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}

@Component
export struct TpDialogActions {
  @Prop cancelLabel: string = '取消';
  @Prop confirmLabel: string = '确定';
  @Prop isDanger: boolean = false;
  @Prop isLoading: boolean = false;
  @Prop confirmEnabled: boolean = true;
  onCancel: () => void = () => {};
  onConfirm: () => void = () => {};

  private pressMod: TpPressModifier = new TpPressModifier(0.96);

  build() {
    Row({ space: 10 }) {
      Button(this.cancelLabel)
        .layoutWeight(1)
        .height(44)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .borderRadius(TpRadius.PILL)
        .enabled(!this.isLoading)
        .attributeModifier(this.pressMod)
        .onClick(() => {
          TpHaptics.light();
          this.onCancel();
        })

      Button(this.isLoading ? '处理中...' : this.confirmLabel)
        .layoutWeight(1)
        .height(44)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.tab_active_fg'))
        .backgroundColor(this.isDanger ? $r('app.color.button_danger') : $r('app.color.accent_color'))
        .borderRadius(TpRadius.PILL)
        .enabled(this.confirmEnabled && !this.isLoading)
        .opacity(this.confirmEnabled && !this.isLoading ? 1 : 0.55)
        .attributeModifier(this.pressMod)
        .onClick(() => {
          TpHaptics.light();
          this.onConfirm();
        })
    }
    .width('100%')
  }
}
