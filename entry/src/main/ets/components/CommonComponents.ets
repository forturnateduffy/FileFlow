import {
  COLOR_CARD,
  COLOR_PRIMARY,
  COLOR_PRIMARY_LIGHT,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  CARD_SHADOW
} from '../common/UiConstants';

@Component
export struct SectionHeader {
  title: string = '';
  actionLabel: string = '';
  onAction: () => void = () => {
  };

  build() {
    Row() {
      Text(this.title)
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
      Blank()
      if (this.actionLabel.length > 0) {
        Row({ space: 2 }) {
          Text(this.actionLabel)
            .fontSize(13)
            .fontColor(COLOR_PRIMARY)
          Image($r('app.media.ic_chevron_right'))
            .width(14)
            .height(14)
        }
        .padding({ left: 8, top: 6, bottom: 6 })
        .onClick(() => {
          this.onAction();
        })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}

@Component
export struct EmptyState {
  icon: Resource = $r('app.media.ic_folder');
  title: string = '';
  hint: string = '';
  actionLabel: string = '';
  onAction: () => void = () => {
  };
  compact: boolean = false;

  build() {
    Column({ space: 10 }) {
      Stack() {
        Image(this.icon)
          .width(this.compact ? 28 : 36)
          .height(this.compact ? 28 : 36)
      }
      .width(this.compact ? 60 : 76)
      .height(this.compact ? 60 : 76)
      .borderRadius(this.compact ? 20 : 24)
      .backgroundColor(COLOR_PRIMARY_LIGHT)

      Text(this.title)
        .fontSize(this.compact ? 15 : 17)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
        .textAlign(TextAlign.Center)
      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
          .textAlign(TextAlign.Center)
          .lineHeight(20)
          .constraintSize({ maxWidth: 320 })
      }
      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .height(38)
          .fontSize(14)
          .fontColor(COLOR_PRIMARY)
          .backgroundColor(COLOR_PRIMARY_LIGHT)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ top: this.compact ? 20 : 34, bottom: this.compact ? 20 : 34, left: 20, right: 20 })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.compact ? '#00FFFFFF' : COLOR_CARD)
    .borderRadius(20)
    .shadow({ radius: 18, color: this.compact ? '#00000000' : CARD_SHADOW, offsetX: 0, offsetY: 6 })
  }
}

@Component
export struct SoftIconButton {
  icon: Resource = $r('app.media.ic_more');
  @Prop buttonSize: number = 40;
  @Prop iconSize: number = 20;
  onTap: () => void = () => {
  };

  build() {
    Stack() {
      Image(this.icon)
        .width(this.iconSize)
        .height(this.iconSize)
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .borderRadius(this.buttonSize / 2)
    .backgroundColor('#F1F6FF')
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
export struct InfoTag {
  label: string = '';
  @Prop tint: string = '#EFF6FF';
  @Prop textColor: string = COLOR_TEXT_SECONDARY;

  build() {
    Text(this.label)
      .fontSize(11)
      .fontColor(this.textColor)
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(this.tint)
      .borderRadius(8)
  }
}
