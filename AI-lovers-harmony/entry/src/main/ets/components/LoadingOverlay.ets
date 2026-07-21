import { AppTheme } from '../common/Theme';

@Component
export struct LoadingOverlay {
  @Prop visible: boolean = false;
  build() {
    if (this.visible) {
      Column() {
        LoadingProgress().color(AppTheme.PRIMARY).width(40).height(40)
      }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#00000033')
    }
  }
}
