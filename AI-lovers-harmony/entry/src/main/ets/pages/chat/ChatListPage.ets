import { router } from '@kit.ArkUI';
import { ChatListViewModel } from '../../viewmodel/ChatListViewModel';
import { ChatSession, sessionAvatar, sessionTitle } from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { EmptyState } from '../../components/EmptyState';
import { AppTheme } from '../../common/Theme';

@Component
export struct ChatListPage {
  @Prop @Watch('onRefresh') refreshKey: number = 0;
  @State vm: ChatListViewModel = new ChatListViewModel();

  aboutToAppear(): void {
    this.vm.load();
  }

  onRefresh(): void {
    this.vm.load();
  }

  build() {
    Column() {
      Row() {
        Text('聊天 / Chats').fontSize(26).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('+').fontSize(24).fontColor(AppTheme.PRIMARY).backgroundColor(Color.Transparent)
          .onClick(() => router.pushUrl({ url: 'pages/chat/NewChatPage' }))
      }.width('100%').padding({ left: 18, right: 10, top: 12, bottom: 8 })

      if (!this.vm.loading && this.vm.sessions.length === 0) {
        EmptyState({ title: '暂无会话 / No chats' })
      }

      List() {
        ForEach(this.vm.sessions, (item: ChatSession) => {
          ListItem() {
            Row({ space: 12 }) {
              AvatarView({ url: sessionAvatar(item), name: sessionTitle(item), avatarSize: 50 })
              Column({ space: 6 }) {
                Text(sessionTitle(item)).fontSize(17).fontWeight(FontWeight.Medium).maxLines(1)
                Text(item.last_message || '开始聊天').fontSize(14)
                  .fontColor(AppTheme.SECONDARY_TEXT).maxLines(1)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              if ((item.unread_count || 0) > 0) {
                Text(`${item.unread_count}`).fontSize(11).fontColor(Color.White)
                  .backgroundColor('#FA5151').padding(5).borderRadius(12)
              }
            }.padding(14).width('100%').onClick(() => router.pushUrl({
              url: 'pages/chat/ChatDetailPage',
              params: { sessionId: item.id, title: sessionTitle(item) }
            }))
          }
        }, (item: ChatSession) => `${item.id}`)
      }.layoutWeight(1).width('100%').divider({ strokeWidth: 1, color: AppTheme.DIVIDER, startMargin: 76 })
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
