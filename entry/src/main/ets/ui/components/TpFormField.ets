import { TpRadius } from '../tokens/TpTokens';

@Builder
function emptyFormSuffix() {
}

@Component
export struct TpFormField {
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Prop value: string = '';
  @Prop inputType: InputType = InputType.Normal;
  @Prop inputHeight: number = 42;
  onValueChange: (val: string) => void = () => {};
  @BuilderParam suffix: () => void = emptyFormSuffix;

  build() {
    Column({ space: 6 }) {
      if (this.label.length > 0) {
        Text(this.label)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }

      Row({ space: 8 }) {
        TextInput({ text: this.value, placeholder: this.placeholder })
          .type(this.inputType)
          .layoutWeight(1)
          .height(this.inputHeight)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .borderRadius(TpRadius.INPUT)
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .padding({ left: 12, right: 12 })
          .onChange((val: string) => {
            this.onValueChange(val);
          })

        this.suffix()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
