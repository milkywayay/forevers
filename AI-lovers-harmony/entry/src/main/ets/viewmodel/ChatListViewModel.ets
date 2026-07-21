import { ChatRepository } from '../repository/ChatRepository';
import { ChatSession } from '../model/Models';

@Observed
export class ChatListViewModel {
  sessions: ChatSession[] = [];
  loading: boolean = false;
  error: string = '';
  private repository: ChatRepository = new ChatRepository();

  async load(): Promise<void> {
    this.loading = true;
    this.error = '';
    try {
      this.sessions = await this.repository.sessions();
    } catch (error) {
      this.error = error instanceof Error ? error.message : '加载失败';
    } finally {
      this.loading = false;
    }
  }
}
