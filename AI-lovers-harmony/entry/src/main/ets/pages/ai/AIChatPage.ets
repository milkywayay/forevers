import { promptAction, router } from '@kit.ArkUI';
import { AIViewModel } from '../../viewmodel/AIViewModel';
import { Message } from '../../model/Models';
import { AppTheme } from '../../common/Theme';

interface AIChatParams {
  characterId?: number;
  name?: string;
}

@Entry
@Component
struct AIChatPage {
  @State vm: AIViewModel = new AIViewModel();
  @State input: string = '';
  @State title: string = 'AI';
  @State ready: boolean = false;
  private characterId: number = 0;

  aboutToAppear(): void {
    const params = router.getParams() as AIChatParams;
    this.characterId = params.characterId || 0;
    this.title = params.name || 'AI';
    this.bootstrap();
  }

  private async bootstrap(): Promise<void> {
    try {
      await this.vm.load();
      await this.vm.openSession(this.characterId);
      this.ready = true;
    } catch (error) {
      promptAction.showToast({ message: error instanceof Error ? error.message : '打开失败' });
    }
  }

  build() {
    Column() {
      Row() {
        Text('‹').fontSize(34).onClick(() => router.back())
        Text(this.title).fontSize(18).fontWeight(FontWeight.Medium).layoutWeight(1).textAlign(TextAlign.Center)
        Text(`${this.vm.remaining()}`).fontColor(AppTheme.PRIMARY)
      }.height(54).padding({ left: 14, right: 14 }).width('100%')

      List({ space: 10 }) {
        ForEach(this.vm.messages, (message: Message) => {
          ListItem() {
            Text(message.content)
              .padding(12)
              .backgroundColor(Color.White)
              .borderRadius(12)
              .fontSize(16)
          }
        }, (message: Message) => `${message.id}`)
      }.layoutWeight(1).width('100%').padding(12).backgroundColor(AppTheme.BACKGROUND)

      Row({ space: 8 }) {
        TextInput({ placeholder: '对角色说点什么…', text: this.input }).layoutWeight(1)
          .onChange((value: string) => this.input = value)
        Button('发送').backgroundColor(AppTheme.PRIMARY).enabled(this.ready).onClick(async () => {
          if (!this.input.trim()) {
            return;
          }
          const text = this.input;
          this.input = '';
          try {
            await this.vm.send(text);
          } catch (error) {
            promptAction.showToast({ message: error instanceof Error ? error.message : '发送失败' });
          }
        })
      }.padding(10).width('100%')
    }.width('100%').height('100%')
  }
}
