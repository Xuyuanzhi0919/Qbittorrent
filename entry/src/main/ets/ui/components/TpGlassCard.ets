import { TpCardModifier } from '../modifiers/TpModifiers';
import { TpRadius } from '../tokens/TpTokens';

@Builder
function emptyCardContent() {
}

@Component
export struct TpGlassCard {
  @Prop cardPadding: number = 16;
  @Prop radius: number = TpRadius.CARD;
  @Prop useRimLight: boolean = true;
  @Prop elevated: boolean = false;
  @Prop contentSpace: number = 12;
  @BuilderParam content: () => void = emptyCardContent;

  private cardMod: TpCardModifier = new TpCardModifier(TpRadius.CARD, true, false);

  aboutToAppear(): void {
    this.cardMod = new TpCardModifier(this.radius, this.useRimLight, this.elevated);
  }

  build() {
    Column({ space: this.contentSpace }) {
      this.content()
    }
    .width('100%')
    .padding(this.cardPadding)
    .attributeModifier(this.cardMod)
  }
}
