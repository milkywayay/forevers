import { preferences } from '@kit.ArkData';
import { AppContext } from './AppContext';

export type ServerRegionId = 'china' | 'siliconValley';

export class ServerRegionRouter {
  private static readonly KEY: string = 'preferred_server_region';

  static detectFromDevice(): ServerRegionId {
    try {
      const locale = Intl.DateTimeFormat().resolvedOptions().locale;
      if (typeof locale === 'string' && locale.toUpperCase().indexOf('CN') >= 0) {
        return 'china';
      }
    } catch (_e) {
      // ignore
    }
    // 时区近似：东八区倾向国内
    try {
      const offsetMin = new Date().getTimezoneOffset();
      if (offsetMin === -480) {
        return 'china';
      }
    } catch (_e2) {
      // ignore
    }
    return 'siliconValley';
  }

  static current(): ServerRegionId {
    try {
      const store = AppContext.getPreferences();
      const saved = store.getSync(ServerRegionRouter.KEY, '') as string;
      if (saved === 'china' || saved === 'siliconValley') {
        return saved;
      }
      const detected = ServerRegionRouter.detectFromDevice();
      store.putSync(ServerRegionRouter.KEY, detected);
      store.flush();
      return detected;
    } catch (_e) {
      return ServerRegionRouter.detectFromDevice();
    }
  }

  static setRegion(region: ServerRegionId): void {
    try {
      const store = AppContext.getPreferences();
      store.putSync(ServerRegionRouter.KEY, region);
      store.flush();
    } catch (_e) {
      // ignore
    }
  }

  static resetToDeviceRegion(): void {
    ServerRegionRouter.setRegion(ServerRegionRouter.detectFromDevice());
  }
}

export class ApiConfig {
  static readonly CHINA_API_BASE: string = 'https://message.cosmicps.com/api';
  static readonly CHINA_SOCKET_URL: string = 'https://message.cosmicps.com';
  static readonly NA_API_BASE: string = 'https://43.162.95.109/api';
  static readonly NA_SOCKET_URL: string = 'https://43.162.95.109';

  static get API_BASE(): string {
    return ServerRegionRouter.current() === 'china'
      ? ApiConfig.CHINA_API_BASE
      : ApiConfig.NA_API_BASE;
  }

  static get SOCKET_URL(): string {
    return ServerRegionRouter.current() === 'china'
      ? ApiConfig.CHINA_SOCKET_URL
      : ApiConfig.NA_SOCKET_URL;
  }

  static readonly PRIVACY_URL: string = 'https://message.cosmicps.com/privacy';
  static readonly TIMEOUT: number = 30000;
  static readonly THEME_DEFAULT: string = '#07C160';
}
