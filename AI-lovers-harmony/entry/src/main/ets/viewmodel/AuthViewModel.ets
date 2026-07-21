import { AuthRepository } from '../repository/AuthRepository';
import { User } from '../model/Models';

@Observed
export class AuthViewModel {
  user?: User;
  loading: boolean = false;
  error: string = '';
  private repository: AuthRepository = new AuthRepository();

  async restore(): Promise<boolean> {
    this.loading = true;
    try {
      this.user = await this.repository.restore();
      return this.repository.hasToken();
    } finally {
      this.loading = false;
    }
  }

  async login(email: string, password: string): Promise<boolean> {
    return this.execute(async () => {
      this.user = await this.repository.login(email, password);
    });
  }

  async register(email: string, password: string, code: string, nickname: string): Promise<boolean> {
    return this.execute(async () => {
      this.user = await this.repository.register(email, password, code, nickname);
    });
  }

  async resetPassword(email: string, code: string, password: string): Promise<boolean> {
    return this.execute(async () => {
      await this.repository.resetPassword(email, code, password);
    });
  }

  sendCode(email: string): Promise<boolean> {
    return this.repository.sendCode(email);
  }

  sendResetCode(email: string): Promise<boolean> {
    return this.repository.sendResetCode(email);
  }

  verify(email: string, code: string): Promise<boolean> {
    return this.repository.verify(email, code);
  }

  logout(): void {
    this.repository.logout();
    this.user = undefined;
  }

  private async execute(action: () => Promise<void>): Promise<boolean> {
    this.loading = true;
    this.error = '';
    try {
      await action();
      return true;
    } catch (error) {
      this.error = error instanceof Error ? error.message : '操作失败';
      return false;
    } finally {
      this.loading = false;
    }
  }
}
