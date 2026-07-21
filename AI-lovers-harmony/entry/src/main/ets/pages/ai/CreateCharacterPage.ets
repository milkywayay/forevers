import { router, promptAction } from '@kit.ArkUI';
import { AIViewModel } from '../../viewmodel/AIViewModel';
import { AppTheme } from '../../common/Theme';
import { languageStore } from '../../common/L10n';

@Entry
@Component
struct CreateCharacterPage {
  @State name: string = '';
  @State personality: string = '';
  @State story: string = '';
  private vm: AIViewModel = new AIViewModel();

  build() {
    Column({ space: 12 }) {
      Row() {
        Button('<').onClick(() => { router.back(); })
        Text(languageStore.text('create')).fontWeight(FontWeight.Bold).margin({ left: 8 })
      }.padding(12).width('100%')
      TextInput({ placeholder: 'Name', text: this.name }).margin(12).height(44).padding(10)
        .backgroundColor(AppTheme.BACKGROUND).borderRadius(12)
        .onChange((v: string) => { this.name = v; })
      TextArea({ placeholder: 'Personality', text: this.personality }).margin(12).height(100).padding(10)
        .backgroundColor(AppTheme.BACKGROUND).borderRadius(12)
        .onChange((v: string) => { this.personality = v; })
      TextArea({ placeholder: 'Background', text: this.story }).margin(12).height(100).padding(10)
        .backgroundColor(AppTheme.BACKGROUND).borderRadius(12)
        .onChange((v: string) => { this.story = v; })
      Button(languageStore.text('save')).width('90%').backgroundColor(AppTheme.PRIMARY).fontColor(Color.White)
        .onClick(async () => {
          try {
            await this.vm.create(this.name, this.personality, this.story);
            router.back();
          } catch (e) {
            promptAction.showToast({ message: e instanceof Error ? e.message : 'error' });
          }
        })
    }.width('100%').height('100%').backgroundColor(Color.White)
  }
}
