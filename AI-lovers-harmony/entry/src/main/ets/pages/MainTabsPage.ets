import { languageStore } from '../common/L10n';
import { AppTheme } from '../common/Theme';
import { ChatListPage } from './chat/ChatListPage';
import { MomentsTab } from './moments/MomentsTab';
import { AITab } from './ai/AITab';
import { ProfileHome } from './profile/ProfileHome';

@Entry
@Component
struct MainTabsPage {
  @State currentIndex: number = 0;
  @State chatKey: number = 0;
  @State momentsKey: number = 0;
  @State aiKey: number = 0;
  @State profileKey: number = 0;
  @State langTick: number = 0;

  private onTabClick(index: number): void {
    if (this.currentIndex === index) {
      if (index === 0) {
        this.chatKey++;
      } else if (index === 1) {
        this.momentsKey++;
      } else if (index === 2) {
        this.aiKey++;
      } else {
        this.profileKey++;
      }
    }
    this.currentIndex = index;
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
      TabContent() {
        ChatListPage({ refreshKey: this.chatKey })
      }.tabBar(this.tabBuilder('chat', 0))

      TabContent() {
        MomentsTab({ refreshKey: this.momentsKey })
      }.tabBar(this.tabBuilder('moments', 1))

      TabContent() {
        AITab({ refreshKey: this.aiKey })
      }.tabBar(this.tabBuilder('ai', 2))

      TabContent() {
        ProfileHome({ refreshKey: this.profileKey })
      }.tabBar(this.tabBuilder('profile', 3))
    }
    .barBackgroundColor(Color.White)
    .onChange((index: number) => this.onTabClick(index))
    .width('100%')
    .height('100%')
  }

  @Builder
  tabBuilder(key: string, index: number) {
    Column({ space: 3 }) {
      Image(this.tabIcon(index))
        .width(22)
        .height(22)
        .colorFilter(this.tabColorFilter(this.currentIndex === index))
      Text(languageStore.text(key))
        .fontSize(11)
        .fontColor(this.currentIndex === index ? AppTheme.PRIMARY : AppTheme.SECONDARY_TEXT)
    }.width('100%').height(52).justifyContent(FlexAlign.Center)
  }

  private tabIcon(index: number): Resource {
    if (index === 0) {
      return $r('app.media.tab_chats');
    }
    if (index === 1) {
      return $r('app.media.tab_moments');
    }
    if (index === 2) {
      return $r('app.media.tab_ai');
    }
    return $r('app.media.tab_profile');
  }

  private tabColorFilter(selected: boolean): ColorFilter {
    // 将黑色模板图标映射为指定 RGB，保留 alpha
    const hex = selected ? AppTheme.PRIMARY : AppTheme.SECONDARY_TEXT;
    const r = Number.parseInt(hex.slice(1, 3), 16);
    const g = Number.parseInt(hex.slice(3, 5), 16);
    const b = Number.parseInt(hex.slice(5, 7), 16);
    return new ColorFilter([
      0, 0, 0, 0, r,
      0, 0, 0, 0, g,
      0, 0, 0, 0, b,
      0, 0, 0, 1, 0
    ]);
  }
}
