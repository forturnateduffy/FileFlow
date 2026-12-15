import {
  COLOR_CARD,
  COLOR_INPUT_BG,
  COLOR_PRIMARY,
  COLOR_TEXT,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  toastMessage
} from '../common/UiConstants';

@CustomDialog
export struct NameInputDialog {
  controller: CustomDialogController;
  title: string = '';
  initialValue: string = '';
  placeholder: string = '';
  hint: string = '';
  confirmText: string = '确定';
  onConfirm: (value: string) => void = () => {
  };
  @State value: string = '';

  aboutToAppear(): void {
    this.value = this.initialValue;
  }

  build() {
    Column({ space: 14 }) {
      Text(this.title)
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
        .width('100%')
      TextInput({ text: this.initialValue, placeholder: this.placeholder })
        .height(48)
        .fontSize(15)
        .fontColor(COLOR_TEXT)
        .placeholderColor(COLOR_TEXT_TERTIARY)
        .backgroundColor(COLOR_INPUT_BG)
        .borderRadius(12)
        .padding({ left: 14, right: 14 })
        .onChange((value: string) => {
          this.value = value;
        })
        .onSubmit(() => {
          this.submit();
        })
      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(12)
          .fontColor(COLOR_TEXT_SECONDARY)
          .lineHeight(18)
          .width('100%')
      }
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .fontColor(COLOR_TEXT_SECONDARY)
          .backgroundColor(COLOR_INPUT_BG)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.controller.close();
          })
        Button(this.confirmText)
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .fontColor(Color.White)
          .backgroundColor(COLOR_PRIMARY)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.submit();
          })
      }
      .width('100%')
    }
    .width(340)
    .padding(22)
    .backgroundColor(COLOR_CARD)
    .borderRadius(24)
    .alignItems(HorizontalAlign.Start)
  }

  submit(): void {
    const name = this.value.trim();
    if (name.length === 0) {
      toastMessage('名称不能为空');
      return;
    }
    this.onConfirm(name);
    this.controller.close();
  }
}
