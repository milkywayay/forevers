import { router } from '@kit.ArkUI';
import { FriendsViewModel } from '../../viewmodel/FriendsViewModel';
import { ChatRepository } from '../../repository/ChatRepository';
import { displayName, avatarOf, User } from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { AppTheme } from '../../common/Theme';

@Entry
@Component
struct NewChatPage {
  @State keyword: string = '';
  @State vm: FriendsViewModel = new FriendsViewModel();
  private chat: ChatRepository = new ChatRepository();

  build() {
    Column() {
      Row() {
        Text('‹').fontSize(36).onClick(() => router.back())
        Text('发起聊天 / New chat').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
      }.height(54).padding({ left: 14, right: 14 })

      TextInput({ placeholder: '搜索昵称或邮箱', text: this.keyword }).margin(14)
        .onChange((value: string) => {
          this.keyword = value;
          this.vm.search(value);
        })

      List() {
        ForEach(this.vm.searchResults, (user: User) => {
          ListItem() {
            Row({ space: 12 }) {
              AvatarView({ url: avatarOf(user), name: displayName(user) })
              Text(displayName(user)).fontSize(17).layoutWeight(1)
              Text('聊天').fontColor(AppTheme.PRIMARY)
            }.padding(14).onClick(async () => {
              const session = await this.chat.start(user.id);
              router.replaceUrl({
                url: 'pages/chat/ChatDetailPage',
                params: { sessionId: session.id, title: displayName(user) }
              });
            })
          }
        }, (user: User) => `${user.id}`)
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
