import { promptAction, router } from '@kit.ArkUI';
import { AIViewModel } from '../../viewmodel/AIViewModel';
import { PaymentProduct } from '../../model/Models';
import { AppTheme } from '../../common/Theme';
import { EmptyState } from '../../components/EmptyState';

@Entry
@Component
struct AIRechargePage {
  @State vm: AIViewModel = new AIViewModel();

  aboutToAppear(): void {
    this.vm.loadProducts();
    this.vm.load();
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('‹').fontSize(34).onClick(() => router.back())
        Text('AI 充值').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
      }.width('100%')
      Text(`剩余次数：${this.vm.remaining()}`).fontColor(AppTheme.PRIMARY).width('100%')
      if (this.vm.products.length === 0) {
        EmptyState({ title: '暂无商品' })
      }
      List({ space: 10 }) {
        ForEach(this.vm.products, (product: PaymentProduct) => {
          ListItem() {
            Row() {
              Column({ space: 4 }) {
                Text(product.title).fontSize(17).fontWeight(FontWeight.Medium)
                Text(`${product.credits} 次`).fontSize(13).fontColor(AppTheme.SECONDARY_TEXT)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              Button(`¥${product.price_cny}`).backgroundColor(AppTheme.PRIMARY).onClick(async () => {
                try {
                  const orderNo = await this.vm.createOrder(product.id);
                  promptAction.showToast({ message: `订单号：${orderNo}` });
                } catch (error) {
                  promptAction.showToast({ message: error instanceof Error ? error.message : '下单失败' });
                }
              })
            }.padding(14).backgroundColor(Color.White).borderRadius(14)
          }
        }, (product: PaymentProduct) => product.id)
      }.layoutWeight(1).width('100%')
      Text('未接入支付 SDK 时仅展示订单号').fontSize(12).fontColor(AppTheme.SECONDARY_TEXT).width('100%')
    }.padding(16).width('100%').height('100%').backgroundColor(AppTheme.BACKGROUND)
  }
}
