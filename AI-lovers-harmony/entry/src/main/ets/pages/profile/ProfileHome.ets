import { router } from '@kit.ArkUI';
import { ProfileRepository } from '../../repository/ProfileRepository';
import { avatarOf, displayName, Moment, momentCover, User } from '../../model/Models';
import { Prefs } from '../../common/Prefs';
import { AvatarView } from '../../components/AvatarView';
import { AppTheme } from '../../common/Theme';
import { languageStore } from '../../common/L10n';

@Component
export struct ProfileHome {
  @Prop @Watch('onRefresh') refreshKey: number = 0;
  @State user?: User = Prefs.getUser();
  @State tab: number = 0;
  @State items: Moment[] = [];
  @State loading: boolean = false;
  private repository: ProfileRepository = new ProfileRepository();

  aboutToAppear(): void {
    this.refreshUser();
    this.loadTab(0);
  }

  onRefresh(): void {
    this.refreshUser();
    this.loadTab(this.tab);
  }

  private async refreshUser(): Promise<void> {
    try {
      const loaded = await this.repository.profile();
      this.user = loaded;
      Prefs.setUser(loaded);
    } catch (_) {
      this.user = Prefs.getUser();
    }
  }

  private async loadTab(index: number): Promise<void> {
    this.tab = index;
    this.loading = true;
    try {
      if (index === 0) {
        this.items = (await this.repository.works()).items || [];
      } else if (index === 1) {
        this.items = (await this.repository.likes()).items || [];
      } else {
        this.items = (await this.repository.comments()).items || [];
      }
    } catch (_) {
      this.items = [];
    } finally {
      this.loading = false;
    }
  }

  build() {
    Column() {
      Row() {
        Blank()
        Text('⚙').fontSize(24).padding(10)
          .onClick(() => router.pushUrl({ url: 'pages/profile/ProfileSettingsPage' }))
      }.width('100%').padding({ right: 8, top: 4 })

      Column({ space: 10 }) {
        AvatarView({ url: avatarOf(this.user), name: displayName(this.user), avatarSize: 86 })
        Text(displayName(this.user)).fontSize(22).fontWeight(FontWeight.Bold)
        Text(this.user?.bio || '这个人很神秘，什么都没写')
          .fontSize(13).fontColor(AppTheme.SECONDARY_TEXT).maxLines(2)
        Row({ space: 18 }) {
          Button(languageStore.text('friends')).backgroundColor(AppTheme.PRIMARY)
            .onClick(() => router.pushUrl({ url: 'pages/profile/FriendsPage' }))
          Button('编辑资料').backgroundColor('#E8F8EF').fontColor(AppTheme.PRIMARY)
            .onClick(() => router.pushUrl({ url: 'pages/profile/EditProfilePage' }))
        }
      }.width('100%').padding({ left: 18, right: 18, bottom: 14 })

      Row() {
        this.tabTitle('作品', 0)
        this.tabTitle('点赞', 1)
        this.tabTitle('评论', 2)
      }.width('100%').height(44)

      Grid() {
        ForEach(this.items, (moment: Moment) => {
          GridItem() {
            Stack() {
              if (momentCover(moment).length > 0) {
                Image(momentCover(moment)).width('100%').height(140).objectFit(ImageFit.Cover)
              } else {
                Text(moment.content || '').fontSize(12).fontColor(Color.White).padding(8).maxLines(5)
              }
            }.width('100%').height(140).backgroundColor('#222')
          }
        }, (moment: Moment) => `${moment.id}-${this.tab}`)
      }.columnsTemplate('1fr 1fr 1fr').columnsGap(2).rowsGap(2).layoutWeight(1).width('100%')
    }.width('100%').height('100%').backgroundColor(Color.White)
  }

  @Builder
  tabTitle(title: string, index: number) {
    Column() {
      Text(title).fontColor(this.tab === index ? AppTheme.PRIMARY : AppTheme.SECONDARY_TEXT)
        .fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Normal)
      if (this.tab === index) {
        Divider().color(AppTheme.PRIMARY).strokeWidth(2).width(28)
      }
    }.layoutWeight(1).justifyContent(FlexAlign.Center).onClick(() => this.loadTab(index))
  }
}
