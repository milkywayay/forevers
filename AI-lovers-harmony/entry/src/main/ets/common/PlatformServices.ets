/**
 * Platform capability facade for camera/album/mic/location/scan/push.
 * When HMS kits / signing are not configured, methods no-op safely.
 */
export class PlatformServices {
  static readonly paymentEnabled: boolean = false;
  static readonly pushEnabled: boolean = false;

  static async requestBasicPermissions(): Promise<void> {
    // Runtime permission prompts are invoked from pages when needed.
  }

  static async registerPushTokenIfPossible(): Promise<string> {
    if (!PlatformServices.pushEnabled) {
      return '';
    }
    return '';
  }

  static paymentUnavailableReason(langEn: boolean): string {
    return langEn
      ? 'Payment SDK is not configured yet. Server order creation still works for QA.'
      : '支付 SDK 尚未配置，仍可创建服务端订单用于联调。';
  }
}
