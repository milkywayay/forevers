import { router } from '@kit.ArkUI';
import { ChatDetailViewModel } from '../../viewmodel/ChatDetailViewModel';
import { Message } from '../../model/Models';
import { Prefs } from '../../common/Prefs';
import { AppTheme } from '../../common/Theme';

interface ChatParams {
  sessionId?: number;
  title?: string;
}

@Entry
@Component
struct ChatDetailPage {
  @State vm: ChatDetailViewModel = new ChatDetailViewModel();
  @State input: string = '';
  @State title: string = '聊天';
  private sessionId: number = 0;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    const params = router.getParams() as ChatParams;
    this.sessionId = params.sessionId || 0;
    this.title = params.title || '聊天';
    this.vm.open(this.sessionId);
  }

  aboutToDisappear(): void {
    this.vm.close();
  }

  private isMine(message: Message): boolean {
    return message.sender_id === (Prefs.getUser()?.id || -1);
  }

  build() {
    Column() {
      Row() {
        Text('‹').fontSize(36).onClick(() => router.back())
        Text(this.title).fontSize(18).fontWeight(FontWeight.Medium).layoutWeight(1).textAlign(TextAlign.Center)
        Text('⋯').fontSize(24)
      }.height(54).width('100%').padding({ left: 14, right: 14 })

      List({ scroller: this.scroller, space: 10 }) {
        ListItem() {
          Text('加载历史消息').fontSize(12).fontColor(AppTheme.PRIMARY).padding(10)
            .onClick(() => this.vm.loadOlder())
        }
        ForEach(this.vm.messages, (message: Message) => {
          ListItem() {
            Row() {
              if (this.isMine(message)) {
                Blank()
              }
              Text(message.content)
                .fontSize(16)
                .fontColor(this.isMine(message) ? Color.White : AppTheme.TEXT)
                .padding(12)
                .backgroundColor(this.isMine(message) ? AppTheme.PRIMARY : Color.White)
                .borderRadius(12)
                .constraintSize({ maxWidth: '76%' })
              if (!this.isMine(message)) {
                Blank()
              }
            }.width('100%')
          }
        }, (message: Message) => `${message.id}`)
      }.layoutWeight(1).width('100%').padding(12).backgroundColor(AppTheme.BACKGROUND)

      Row({ space: 8 }) {
        TextInput({ placeholder: '输入消息…', text: this.input }).layoutWeight(1).backgroundColor(Color.White)
          .onChange((value: string) => this.input = value)
        Button('发送').backgroundColor(AppTheme.PRIMARY).onClick(async () => {
          if (await this.vm.send(this.input)) {
            this.input = '';
            this.scroller.scrollEdge(Edge.Bottom);
          }
        })
      }.padding(10).width('100%').backgroundColor('#F7F7F7')
    }.width('100%').height('100%')
  }
}
