import { router } from '@kit.ArkUI';
import { MomentsViewModel } from '../../viewmodel/MomentsViewModel';
import { isMomentLiked, Moment, momentCover } from '../../model/Models';
import { AvatarView } from '../../components/AvatarView';
import { EmptyState } from '../../components/EmptyState';
import { AppTheme } from '../../common/Theme';

@Component
export struct MomentsTab {
  @Prop @Watch('onRefresh') refreshKey: number = 0;
  @State vm: MomentsViewModel = new MomentsViewModel();

  aboutToAppear(): void {
    this.vm.load();
  }

  onRefresh(): void {
    this.vm.load(true);
  }

  build() {
    Column() {
      Row() {
        Text('朋友圈 / Moments').fontSize(25).fontWeight(FontWeight.Bold).layoutWeight(1)
        Button('＋').fontSize(22).fontColor(AppTheme.PRIMARY).backgroundColor(Color.Transparent)
          .onClick(() => router.pushUrl({ url: 'pages/moments/PostMomentPage' }))
      }.padding({ left: 18, right: 10, top: 10, bottom: 8 }).width('100%')

      if (!this.vm.loading && this.vm.moments.length === 0) {
        EmptyState({ title: '还没有动态 / No moments' })
      }

      Swiper() {
        ForEach(this.vm.moments, (moment: Moment, index: number) => {
          Stack({ alignContent: Alignment.Bottom }) {
            if (momentCover(moment).length > 0) {
              Image(momentCover(moment)).width('100%').height('100%').objectFit(ImageFit.Cover)
            } else {
              Column().width('100%').height('100%').backgroundColor('#18221D')
            }
            Row({ space: 12 }) {
              AvatarView({
                url: moment.avatar_url || '',
                name: moment.nickname || 'U',
                avatarSize: 42
              })
              Column({ space: 6 }) {
                Text(moment.nickname || '用户').fontColor(Color.White).fontWeight(FontWeight.Bold)
                Text(moment.content || '').fontColor(Color.White).fontSize(16).maxLines(4)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              Column({ space: 18 }) {
                Text(isMomentLiked(moment) ? '♥' : '♡').fontSize(30)
                  .fontColor(isMomentLiked(moment) ? '#FA5151' : Color.White)
                  .onClick(() => this.vm.like(index))
                Text(`${moment.like_count || 0}`).fontColor(Color.White)
                Text('💬').fontSize(24)
                Text(`${moment.comment_count || 0}`).fontColor(Color.White)
              }
            }.padding(18).width('100%')
            .linearGradient({ angle: 0, colors: [['#CC000000', 0.0], ['#00000000', 1.0]] })
          }.width('100%').height('100%')
        }, (moment: Moment) => `${moment.id}`)
      }.vertical(true).loop(false).layoutWeight(1).width('100%').backgroundColor(Color.Black)
    }.width('100%').height('100%')
  }
}
