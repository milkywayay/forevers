import { router } from '@kit.ArkUI';
import { AIViewModel } from '../../viewmodel/AIViewModel';
import { VirtualCharacter } from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { EmptyState } from '../../components/EmptyState';
import { AppTheme } from '../../common/Theme';
import { languageStore } from '../../common/L10n';

@Component
export struct AITab {
  @Prop @Watch('onRefresh') refreshKey: number = 0;
  @State vm: AIViewModel = new AIViewModel();

  aboutToAppear(): void {
    this.vm.load();
  }

  onRefresh(): void {
    this.vm.load();
  }

  build() {
    Column() {
      Row() {
        Text('AI角色 / Characters').fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button(languageStore.text('create')).fontSize(13).backgroundColor(AppTheme.PRIMARY)
          .onClick(() => router.pushUrl({ url: 'pages/ai/CreateCharacterPage' }))
      }.padding({ left: 18, right: 12, top: 12, bottom: 8 }).width('100%')

      Text(`${languageStore.text('remaining')}: ${this.vm.remaining()}`)
        .width('100%').padding({ left: 18, right: 18, bottom: 8 }).fontColor(AppTheme.PRIMARY)
        .onClick(() => router.pushUrl({ url: 'pages/ai/AIRechargePage' }))

      if (!this.vm.loading && this.vm.characters.length === 0) {
        EmptyState({ title: '还没有角色', detail: '点击右上角创建' })
      }

      List({ space: 10 }) {
        ForEach(this.vm.characters, (item: VirtualCharacter) => {
          ListItem() {
            Row({ space: 12 }) {
              AvatarView({ url: item.avatar_url || '', name: item.name, avatarSize: 54 })
              Column({ space: 4 }) {
                Text(item.name).fontSize(17).fontWeight(FontWeight.Medium)
                Text(item.background_story || item.personality || '').fontSize(13)
                  .fontColor(AppTheme.SECONDARY_TEXT).maxLines(2)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.padding(14).backgroundColor(Color.White).borderRadius(14)
            .onClick(() => router.pushUrl({
              url: 'pages/ai/AIChatPage',
              params: { characterId: item.id, name: item.name }
            }))
          }
        }, (item: VirtualCharacter) => `${item.id}`)
      }.layoutWeight(1).width('100%').padding({ left: 14, right: 14 })
    }.width('100%').height('100%').backgroundColor(AppTheme.BACKGROUND)
  }
}
