import { router, promptAction } from '@kit.ArkUI';
import { AuthViewModel } from '../../viewmodel/AuthViewModel';
import { ProfileRepository } from '../../repository/ProfileRepository';
import { languageStore } from '../../common/L10n';
import { AppTheme } from '../../common/Theme';

@Entry
@Component
struct ProfileSettingsPage {
  private auth: AuthViewModel = new AuthViewModel();
  private profileRepo: ProfileRepository = new ProfileRepository();

  build() {
    Column() {
      Row() {
        Button('<').onClick(() => { router.back(); })
        Text(languageStore.text('settings')).fontWeight(FontWeight.Bold).margin({ left: 8 })
      }.padding(12).width('100%')

      List() {
        ListItem() {
          Row() {
            Text(languageStore.text('logout') === 'Log out' ? 'Language' : '语言')
            Blank()
            Button(languageStore.language === 'en' ? 'EN' : '中文')
              .onClick(() => { languageStore.toggle(); })
          }.padding(16).width('100%')
        }
        ListItem() {
          Text(languageStore.text('logout')).padding(16).fontColor(AppTheme.DANGER).width('100%')
            .onClick(() => {
              this.auth.logout();
              router.replaceUrl({ url: 'pages/auth/LoginPage' });
            })
        }
        ListItem() {
          Text(languageStore.language === 'en' ? 'Delete account' : '删除账户')
            .padding(16).fontColor(AppTheme.DANGER).width('100%')
            .onClick(async () => {
              try {
                await this.profileRepo.deleteAccount();
                router.replaceUrl({ url: 'pages/auth/LoginPage' });
              } catch (e) {
                promptAction.showToast({ message: e instanceof Error ? e.message : 'error' });
              }
            })
        }
      }.layoutWeight(1).divider({ strokeWidth: 0.5, color: AppTheme.DIVIDER })
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
