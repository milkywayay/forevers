import { ChatRepository } from '../repository/ChatRepository';
import { Message } from '../model/Models';
import { socketClient, SocketPayload } from '../network/SocketClient';

@Observed
export class ChatDetailViewModel {
  messages: Message[] = [];
  loading: boolean = false;
  sending: boolean = false;
  private page: number = 1;
  private sessionId: number = 0;
  private repository: ChatRepository = new ChatRepository();

  async open(sessionId: number): Promise<void> {
    this.sessionId = sessionId;
    this.page = 1;
    this.loading = true;
    try {
      const result = await this.repository.messages(sessionId, this.page);
      this.messages = result.items || [];
      socketClient.off('message');
      socketClient.on('message', (payload: SocketPayload) => {
        const parsed = this.parseIncoming(payload);
        if (parsed) {
          const next: Message[] = this.messages.slice();
          next.push(parsed);
          this.messages = next;
        }
      });
      socketClient.connect(sessionId);
    } finally {
      this.loading = false;
    }
  }

  async loadOlder(): Promise<void> {
    this.page++;
    const result = await this.repository.messages(this.sessionId, this.page);
    const older: Message[] = result.items || [];
    const merged: Message[] = older.concat(this.messages);
    this.messages = merged;
  }

  async send(content: string): Promise<boolean> {
    if (!content.trim()) {
      return false;
    }
    this.sending = true;
    try {
      const message = await this.repository.send(this.sessionId, content.trim());
      const next: Message[] = this.messages.slice();
      next.push(message);
      this.messages = next;
      return true;
    } catch (_) {
      return false;
    } finally {
      this.sending = false;
    }
  }

  close(): void {
    socketClient.off('message');
    socketClient.disconnect();
  }

  private parseIncoming(payload: SocketPayload): Message | undefined {
    const raw = payload['message'];
    if (typeof raw === 'string') {
      try {
        return JSON.parse(raw) as Message;
      } catch (_) {
        return undefined;
      }
    }
    if (raw && typeof raw === 'object') {
      return raw as Message;
    }
    if (payload['content'] !== undefined) {
      return payload as Object as Message;
    }
    return undefined;
  }
}
