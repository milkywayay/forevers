import { promptAction, router } from '@kit.ArkUI';
import { ProfileRepository } from '../../repository/ProfileRepository';
import { FriendsRepository } from '../../repository/FriendsRepository';
import { ChatRepository } from '../../repository/ChatRepository';
import { avatarOf, displayName, Moment, momentCover, User } from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { AppTheme } from '../../common/Theme';
import { ApiService } from '../../network/ApiService';

interface OtherUserParams {
  userId?: number;
}

@Entry
@Component
struct OtherUserPage {
  @State user?: User = undefined;
  @State moments: Moment[] = [];
  private userId: number = 0;
  private profile: ProfileRepository = new ProfileRepository();
  private friends: FriendsRepository = new FriendsRepository();
  private chat: ChatRepository = new ChatRepository();

  aboutToAppear(): void {
    const params = router.getParams() as OtherUserParams;
    this.userId = params.userId || 0;
    this.load();
  }

  private async load(): Promise<void> {
    this.user = await this.profile.user(this.userId);
    this.moments = (await ApiService.userMoments(this.userId)).items || [];
  }

  build() {
    Column() {
      Row() {
        Text('‹').fontSize(34).onClick(() => router.back())
        Text('用户主页').fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
      }.width('100%').padding({ left: 14, right: 14, top: 8 })

      Column({ space: 10 }) {
        AvatarView({ url: avatarOf(this.user), name: displayName(this.user), avatarSize: 80 })
        Text(displayName(this.user)).fontSize(22).fontWeight(FontWeight.Bold)
        Text(this.user?.bio || '').fontSize(13).fontColor(AppTheme.SECONDARY_TEXT)
        Row({ space: 12 }) {
          Button('加好友').backgroundColor(AppTheme.PRIMARY).onClick(async () => {
            await this.friends.request(this.userId);
            promptAction.showToast({ message: '已发送请求' });
          })
          Button('发消息').backgroundColor('#E8F8EF').fontColor(AppTheme.PRIMARY).onClick(async () => {
            const session = await this.chat.start(this.userId);
            router.pushUrl({
              url: 'pages/chat/ChatDetailPage',
              params: { sessionId: session.id, title: displayName(this.user) }
            });
          })
        }
      }.padding(16).width('100%')

      Grid() {
        ForEach(this.moments, (moment: Moment) => {
          GridItem() {
            Stack() {
              if (momentCover(moment).length > 0) {
                Image(momentCover(moment)).width('100%').height(130).objectFit(ImageFit.Cover)
              } else {
                Text(moment.content || '').fontSize(12).fontColor(Color.White).padding(8)
              }
            }.width('100%').height(130).backgroundColor('#222')
          }
        }, (moment: Moment) => `${moment.id}`)
      }.columnsTemplate('1fr 1fr 1fr').columnsGap(2).rowsGap(2).layoutWeight(1).width('100%')
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
