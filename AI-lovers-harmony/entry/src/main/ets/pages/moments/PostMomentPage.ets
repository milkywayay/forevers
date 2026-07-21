import { router, promptAction } from '@kit.ArkUI';
import { MomentsViewModel } from '../../viewmodel/MomentsViewModel';
import { AppTheme } from '../../common/Theme';
import { languageStore } from '../../common/L10n';

@Entry
@Component
struct PostMomentPage {
  @State content: string = '';
  @State momentVisibility: string = 'friends';
  private vm: MomentsViewModel = new MomentsViewModel();

  build() {
    Column({ space: 12 }) {
      Row() {
        Button(languageStore.text('logout') === 'Log out' ? 'Cancel' : '取消').onClick(() => { router.back(); })
        Blank()
        Text(languageStore.text('post')).fontWeight(FontWeight.Bold)
        Blank()
        Button(languageStore.text('post')).backgroundColor(AppTheme.PRIMARY).fontColor(Color.White)
          .onClick(async () => {
            try {
              await this.vm.post(this.content, this.momentVisibility);
              promptAction.showToast({ message: 'OK' });
              router.back();
            } catch (e) {
              promptAction.showToast({ message: e instanceof Error ? e.message : 'error' });
            }
          })
      }.width('100%').padding(12)

      TextArea({ placeholder: '...', text: this.content })
        .height(160).padding(12).backgroundColor(AppTheme.BACKGROUND).borderRadius(12)
        .margin({ left: 12, right: 12 })
        .onChange((v: string) => { this.content = v; })

      Text(languageStore.text('friendsOnly') + ' / ' + languageStore.text('public'))
        .margin({ left: 12 }).fontColor(AppTheme.SECONDARY_TEXT)
      Row({ space: 12 }) {
        Button(languageStore.text('friendsOnly'))
          .backgroundColor(this.momentVisibility === 'friends' ? AppTheme.PRIMARY : AppTheme.BACKGROUND)
          .fontColor(this.momentVisibility === 'friends' ? Color.White : AppTheme.TEXT)
          .onClick(() => { this.momentVisibility = 'friends'; })
        Button(languageStore.text('public'))
          .backgroundColor(this.momentVisibility === 'public' ? AppTheme.PRIMARY : AppTheme.BACKGROUND)
          .fontColor(this.momentVisibility === 'public' ? Color.White : AppTheme.TEXT)
          .onClick(() => { this.momentVisibility = 'public'; })
      }.padding(12)
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
