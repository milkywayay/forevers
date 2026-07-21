import { AppTheme } from '../common/Theme';

@Component
export struct EmptyState {
  @Prop message: string = '';
  @Prop title: string = '';
  @Prop detail: string = '';
  build() {
    Column({ space: 8 }) {
      Text(this.title || this.message).fontSize(14).fontColor(AppTheme.SECONDARY_TEXT)
      if (this.detail) {
        Text(this.detail).fontSize(12).fontColor(AppTheme.SECONDARY_TEXT)
      }
    }.width('100%').padding(40).justifyContent(FlexAlign.Center)
  }
}
