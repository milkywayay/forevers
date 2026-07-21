import { AppTheme } from '../common/Theme';

@Component
export struct PrimaryButton {
  @Prop title: string = '';
  @Prop disabled: boolean = false;
  action: () => void = () => {};
  build() {
    Button(this.title)
      .width('100%').height(48).fontSize(16).fontColor(Color.White)
      .backgroundColor(this.disabled ? '#A8DCBA' : AppTheme.PRIMARY)
      .borderRadius(24).enabled(!this.disabled).onClick(this.action)
  }
}
