import { ApiService } from '../network/ApiService';
import { Prefs } from '../common/Prefs';
import { AuthResponse, User } from '../model/Models';

export class AuthRepository {
  currentUser(): User | undefined {
    return Prefs.getUser();
  }

  hasToken(): boolean {
    return Prefs.getToken().length > 0;
  }

  async restore(): Promise<User | undefined> {
    if (!this.hasToken()) {
      return undefined;
    }
    try {
      const result = await ApiService.verify();
      if (result.valid && result.user) {
        Prefs.setUser(result.user);
        return result.user;
      }
      return Prefs.getUser();
    } catch (_) {
      return Prefs.getUser();
    }
  }

  async login(email: string, password: string): Promise<User> {
    const result: AuthResponse = await ApiService.login(email, password);
    Prefs.setToken(result.token);
    Prefs.setUser(result.user);
    return result.user;
  }

  async register(email: string, password: string, code: string, nickname: string): Promise<User> {
    const result = await ApiService.register(email, password, code, nickname);
    Prefs.setToken(result.token);
    Prefs.setUser(result.user);
    return result.user;
  }

  async sendCode(email: string): Promise<boolean> {
    await ApiService.sendCode(email);
    return true;
  }

  async sendResetCode(email: string): Promise<boolean> {
    await ApiService.sendResetCode(email);
    return true;
  }

  async resetPassword(email: string, code: string, password: string): Promise<boolean> {
    await ApiService.resetPassword(email, code, password);
    return true;
  }

  async verify(email: string, code: string): Promise<boolean> {
    await ApiService.verifyCode(email, code);
    return true;
  }

  logout(): void {
    Prefs.clearAuth();
  }
}
