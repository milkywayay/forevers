import { promptAction, router } from '@kit.ArkUI';
import { FriendsViewModel } from '../../viewmodel/FriendsViewModel';
import {
  Friendship, User, friendDisplayName, friendUserId, displayName, avatarOf
} from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { EmptyState } from '../../components/EmptyState';
import { AppTheme } from '../../common/Theme';

@Entry
@Component
struct FriendsPage {
  @State vm: FriendsViewModel = new FriendsViewModel();
  @State keyword: string = '';

  aboutToAppear(): void {
    this.vm.load();
  }

  build() {
    Column() {
      Row() {
        Text('‹').fontSize(34).onClick(() => router.back())
        Text('好友').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
      }.height(54).padding({ left: 14, right: 14 }).width('100%')

      TextInput({ placeholder: '搜索用户', text: this.keyword }).margin(12)
        .onChange((value: string) => {
          this.keyword = value;
          this.vm.search(value);
        })

      if (this.vm.requests.length > 0) {
        Text('好友请求').fontSize(14).fontColor(AppTheme.SECONDARY_TEXT).padding({ left: 14, bottom: 6 })
        ForEach(this.vm.requests, (item: Friendship) => {
          Row({ space: 10 }) {
            AvatarView({ url: item.avatar_url || '', name: friendDisplayName(item) })
            Text(friendDisplayName(item)).layoutWeight(1)
            Button('接受').backgroundColor(AppTheme.PRIMARY).onClick(async () => {
              await this.vm.accept(friendUserId(item));
              promptAction.showToast({ message: '已接受' });
            })
          }.padding(12).width('100%')
        }, (item: Friendship) => `req-${item.id}`)
      }

      if (this.keyword.length > 0) {
        List() {
          ForEach(this.vm.searchResults, (user: User) => {
            ListItem() {
              Row({ space: 12 }) {
                AvatarView({ url: avatarOf(user), name: displayName(user) })
                Text(displayName(user)).layoutWeight(1).fontSize(16)
                Button('加好友').backgroundColor(AppTheme.PRIMARY).onClick(async () => {
                  await this.vm.add(user.id);
                  promptAction.showToast({ message: '已发送请求' });
                })
              }.padding(12).onClick(() => router.pushUrl({
                url: 'pages/profile/OtherUserPage',
                params: { userId: user.id }
              }))
            }
          }, (user: User) => `search-${user.id}`)
        }.layoutWeight(1).width('100%')
      } else if (this.vm.friends.length > 0) {
        List() {
          ForEach(this.vm.friends, (item: Friendship) => {
            ListItem() {
              Row({ space: 12 }) {
                AvatarView({ url: item.avatar_url || '', name: friendDisplayName(item) })
                Text(friendDisplayName(item)).layoutWeight(1).fontSize(16)
              }.padding(12).onClick(() => router.pushUrl({
                url: 'pages/profile/OtherUserPage',
                params: { userId: friendUserId(item) }
              }))
            }
          }, (item: Friendship) => `friend-${item.id}`)
        }.layoutWeight(1).width('100%')
      } else if (!this.vm.loading) {
        EmptyState({ title: '还没有好友' })
      }
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
