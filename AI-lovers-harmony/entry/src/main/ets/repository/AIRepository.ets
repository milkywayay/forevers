import { ApiService } from '../network/ApiService';
import { AIBillingStatus, ChatSession, Message, PaymentOrder, PaymentProduct, VirtualCharacter } from '../model/Models';

export class AIRepository {
  characters(): Promise<VirtualCharacter[]> {
    return ApiService.characters();
  }

  billing(): Promise<AIBillingStatus> {
    return ApiService.aiBilling();
  }

  create(name: string, personality: string, description: string): Promise<VirtualCharacter> {
    return ApiService.createCharacter(name, personality, description);
  }

  createSession(characterId: number): Promise<ChatSession> {
    return ApiService.createVirtualSession(characterId);
  }

  async chat(sessionId: number, content: string): Promise<Message[]> {
    const userMsg = await ApiService.sendMessage(sessionId, content);
    const reply = await ApiService.aiReply(sessionId, content);
    return [userMsg, reply];
  }

  products(): Promise<PaymentProduct[]> {
    return ApiService.paymentProducts();
  }

  order(productId: string): Promise<PaymentOrder> {
    return ApiService.createPayment(productId, 'alipay');
  }
}
