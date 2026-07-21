import { router } from '@kit.ArkUI';
import { MomentsRepository } from '../../repository/MomentsRepository';
import { ApiService } from '../../network/ApiService';
import { AppTheme } from '../../common/Theme';
import { Moment, MomentComment } from '../../model/Models';
import { languageStore } from '../../common/L10n';

@Entry
@Component
struct MomentFeedPage {
  @State moment: Moment | undefined = undefined;
  @State comments: MomentComment[] = [];
  @State input: string = '';
  @State danmakuOn: boolean = true;
  private repo: MomentsRepository = new MomentsRepository();
  private momentId: number = 0;

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>;
    this.momentId = Number(params['momentId'] || 0);
    this.load();
  }

  private async load(): Promise<void> {
    this.comments = await ApiService.comments(this.momentId);
  }

  build() {
    Column() {
      Row() {
        Button(languageStore.text('logout') === 'Log out' ? 'Close' : '关闭').onClick(() => { router.back(); })
        Blank()
        Button(this.danmakuOn ? '💬' : '💭').onClick(() => { this.danmakuOn = !this.danmakuOn; })
      }.width('100%').padding(12)

      Column({ space: 12 }) {
        Text(`Moment #${this.momentId}`).fontSize(20).fontWeight(FontWeight.Bold).fontColor(Color.White)
        if (this.danmakuOn) {
          ForEach(this.comments.slice(0, 8), (c: MomentComment) => {
            Text(`${c.nickname || 'user'}: ${c.content}`).fontColor('#FFFFFFCC').fontSize(13)
          }, (c: MomentComment) => `${c.id}`)
        }
      }.layoutWeight(1).justifyContent(FlexAlign.Center).padding(20)

      Row({ space: 8 }) {
        TextInput({ placeholder: languageStore.language === 'en' ? 'Add a comment…' : '发条弹幕…', text: this.input })
          .layoutWeight(1).height(44).padding(10).backgroundColor('#333').fontColor(Color.White).borderRadius(22)
          .onChange((v: string) => { this.input = v; })
        Button(languageStore.text('send')).onClick(async () => {
          const text = this.input.trim();
          if (!text) { return; }
          await this.repo.comment(this.momentId, text);
          this.input = '';
          await this.load();
        })
      }.padding(12)
    }.width('100%').height('100%').backgroundColor(Color.Black)
  }
}
