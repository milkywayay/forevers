import { promptAction, router } from '@kit.ArkUI';
import { ProfileRepository } from '../../repository/ProfileRepository';
import { Prefs } from '../../common/Prefs';
import { AppTheme } from '../../common/Theme';
import { PrimaryButton } from '../../components/PrimaryButton';

@Entry
@Component
struct EditProfilePage {
  @State nickname: string = Prefs.getUser()?.nickname || '';
  @State bio: string = Prefs.getUser()?.bio || '';
  @State loading: boolean = false;
  private repository: ProfileRepository = new ProfileRepository();

  build() {
    Column({ space: 14 }) {
      Row() {
        Text('‹').fontSize(34).onClick(() => router.back())
        Text('编辑资料').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
      }.width('100%')
      TextInput({ placeholder: '昵称', text: this.nickname }).onChange((value: string) => this.nickname = value)
      TextArea({ placeholder: '个性签名', text: this.bio }).height(140)
        .onChange((value: string) => this.bio = value)
      PrimaryButton({
        title: '保存',
        disabled: this.loading,
        action: async () => {
          this.loading = true;
          try {
            const user = await this.repository.updateNicknameAndBio(this.nickname, this.bio);
            Prefs.setUser(user);
            promptAction.showToast({ message: '已保存' });
            router.back();
          } catch (error) {
            promptAction.showToast({ message: error instanceof Error ? error.message : '保存失败' });
          } finally {
            this.loading = false;
          }
        }
      })
    }.padding(18).width('100%').height('100%').backgroundColor(Color.White)
  }
}
