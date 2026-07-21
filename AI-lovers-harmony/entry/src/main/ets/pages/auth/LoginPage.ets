import { promptAction, router } from '@kit.ArkUI';
import { AuthViewModel } from '../../viewmodel/AuthViewModel';
import { AppTheme } from '../../common/Theme';
import { languageStore } from '../../common/L10n';
import { PrimaryButton } from '../../components/PrimaryButton';

@Entry
@Component
struct LoginPage {
  @State email: string = '';
  @State password: string = '';
  @State code: string = '';
  @State nickname: string = '';
  @State mode: number = 0;
  @State agreed: boolean = false;
  @State loading: boolean = false;
  @State languageTick: number = 0;
  private auth: AuthViewModel = new AuthViewModel();

  private modeTitle(): string {
    if (this.mode === 0) {
      return languageStore.text('login');
    }
    if (this.mode === 1) {
      return languageStore.text('register');
    }
    return languageStore.text('forgot');
  }

  private async submit(): Promise<void> {
    if (!this.agreed) {
      promptAction.showToast({ message: languageStore.text('agree') });
      return;
    }
    this.loading = true;
    let ok = false;
    if (this.mode === 0) {
      ok = await this.auth.login(this.email, this.password);
    } else if (this.mode === 1) {
      const name = this.nickname.length > 0 ? this.nickname : this.email.split('@')[0];
      ok = await this.auth.register(this.email, this.password, this.code, name);
    } else {
      ok = await this.auth.resetPassword(this.email, this.code, this.password);
      if (ok) {
        promptAction.showToast({ message: '密码已重置，请登录' });
        this.mode = 0;
        this.loading = false;
        return;
      }
    }
    this.loading = false;
    if (ok) {
      router.clear();
      router.replaceUrl({ url: 'pages/MainTabsPage' });
    } else {
      promptAction.showToast({ message: this.auth.error || '操作失败' });
    }
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Row() {
          Text('浮生寰语').fontSize(30).fontWeight(FontWeight.Bold).fontColor(AppTheme.PRIMARY).layoutWeight(1)
          Button(languageStore.language === 'zh' ? 'EN' : '中文')
            .type(ButtonType.Normal)
            .onClick(() => {
              languageStore.toggle();
              this.languageTick++;
            })
        }.width('100%')

        Text(this.modeTitle()).fontSize(22).fontWeight(FontWeight.Medium).width('100%')

        TextInput({ placeholder: languageStore.text('email'), text: this.email })
          .type(InputType.Email)
          .onChange((value: string) => this.email = value)

        if (this.mode === 1) {
          TextInput({ placeholder: '昵称 / Nickname', text: this.nickname })
            .onChange((value: string) => this.nickname = value)
        }

        if (this.mode !== 0) {
          Row({ space: 8 }) {
            TextInput({ placeholder: languageStore.text('code'), text: this.code })
              .layoutWeight(1)
              .onChange((value: string) => this.code = value)
            Button(languageStore.text('sendCode')).backgroundColor(AppTheme.PRIMARY).onClick(async () => {
              try {
                if (this.mode === 2) {
                  await this.auth.sendResetCode(this.email);
                } else {
                  await this.auth.sendCode(this.email);
                }
                promptAction.showToast({ message: '验证码已发送 / Code sent' });
              } catch (error) {
                promptAction.showToast({ message: error instanceof Error ? error.message : '发送失败' });
              }
            })
          }
        }

        TextInput({ placeholder: languageStore.text('password'), text: this.password })
          .type(InputType.Password)
          .onChange((value: string) => this.password = value)

        Row() {
          Checkbox({ name: 'privacy', group: 'auth' })
            .select(this.agreed)
            .selectedColor(AppTheme.PRIMARY)
            .onChange((value: boolean) => this.agreed = value)
          Text(languageStore.text('agree')).fontSize(13).fontColor(AppTheme.SECONDARY_TEXT)
        }.width('100%')

        PrimaryButton({
          title: this.mode === 2 ? '重置密码' : this.modeTitle(),
          disabled: this.loading,
          action: () => {
            this.submit();
          }
        })

        Row() {
          Text(this.mode === 0 ? languageStore.text('register') : languageStore.text('login'))
            .fontColor(AppTheme.PRIMARY)
            .onClick(() => this.mode = this.mode === 0 ? 1 : 0)
          Blank()
          Text(languageStore.text('forgot')).fontColor(AppTheme.PRIMARY).onClick(() => this.mode = 2)
        }.width('100%')
      }.padding(28).width('100%')
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
