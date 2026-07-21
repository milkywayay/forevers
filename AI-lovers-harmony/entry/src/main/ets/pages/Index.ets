import { router } from '@kit.ArkUI';
import { AuthViewModel } from '../viewmodel/AuthViewModel';
import { AppTheme } from '../common/Theme';
import { languageStore } from '../common/L10n';

@Entry
@Component
struct Index {
  private auth: AuthViewModel = new AuthViewModel();
  @State tip: string = 'Loading…';

  aboutToAppear(): void {
    this.tip = languageStore.text('loading');
    this.route();
  }

  private async route(): Promise<void> {
    const loggedIn = await this.auth.restore();
    router.replaceUrl({ url: loggedIn ? 'pages/MainTabsPage' : 'pages/auth/LoginPage' });
  }

  build() {
    Column({ space: 16 }) {
      Text(languageStore.text('login') === 'Log in' ? 'VanishWord' : '浮生寰语')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.PRIMARY)
      LoadingProgress().width(36).height(36).color(AppTheme.PRIMARY)
      Text(this.tip).fontSize(14).fontColor(AppTheme.SECONDARY_TEXT)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.White)
  }
}
