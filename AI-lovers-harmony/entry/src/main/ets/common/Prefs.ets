import { preferences } from '@kit.ArkData';
import { AppContext } from './AppContext';
import { User } from '../model/Models';

export class Prefs {
  private static readonly TOKEN: string = 'token';
  private static readonly USER: string = 'user';
  private static readonly LANGUAGE: string = 'language';

  private static store(): preferences.Preferences {
    return AppContext.getPreferences();
  }

  static getToken(): string {
    return Prefs.store().getSync(Prefs.TOKEN, '') as string;
  }

  static setToken(value: string): void {
    Prefs.store().putSync(Prefs.TOKEN, value);
    Prefs.store().flush();
  }

  static getUser(): User | undefined {
    const json = Prefs.store().getSync(Prefs.USER, '') as string;
    if (!json) {
      return undefined;
    }
    try {
      return JSON.parse(json) as User;
    } catch (_e) {
      return undefined;
    }
  }

  static setUser(user: User): void {
    Prefs.store().putSync(Prefs.USER, JSON.stringify(user));
    Prefs.store().flush();
  }

  static getLanguage(): string {
    return Prefs.store().getSync(Prefs.LANGUAGE, 'system') as string;
  }

  static setLanguage(value: string): void {
    Prefs.store().putSync(Prefs.LANGUAGE, value);
    Prefs.store().flush();
  }

  static clearAuth(): void {
    Prefs.store().deleteSync(Prefs.TOKEN);
    Prefs.store().deleteSync(Prefs.USER);
    Prefs.store().flush();
  }
}
