import { ApiService } from '../network/ApiService';
import { ChatSession, Message, MessagesResponse } from '../model/Models';

export class ChatRepository {
  sessions(): Promise<ChatSession[]> {
    return ApiService.sessions();
  }

  messages(id: number, page: number): Promise<MessagesResponse> {
    return ApiService.messages(id, page);
  }

  send(id: number, content: string): Promise<Message> {
    return ApiService.sendMessage(id, content);
  }

  start(userId: number): Promise<ChatSession> {
    return ApiService.createSession(userId);
  }
}
