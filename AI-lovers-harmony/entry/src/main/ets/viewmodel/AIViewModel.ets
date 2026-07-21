import { AIRepository } from '../repository/AIRepository';
import {
  AIBillingStatus, billingRemaining, ChatSession, Message, PaymentProduct, VirtualCharacter
} from '../model/Models';

@Observed
export class AIViewModel {
  characters: VirtualCharacter[] = [];
  products: PaymentProduct[] = [];
  billing: AIBillingStatus = { free_limit: 0, used: 0, credits: 0 };
  messages: Message[] = [];
  sessionId: number = 0;
  loading: boolean = false;
  private repository: AIRepository = new AIRepository();

  remaining(): number {
    return billingRemaining(this.billing);
  }

  async load(): Promise<void> {
    this.loading = true;
    try {
      this.characters = await this.repository.characters();
      this.billing = await this.repository.billing();
    } finally {
      this.loading = false;
    }
  }

  async loadProducts(): Promise<void> {
    this.products = await this.repository.products();
  }

  async create(name: string, personality: string, description: string): Promise<VirtualCharacter> {
    const item = await this.repository.create(name, personality, description);
    this.characters = [...this.characters, item];
    return item;
  }

  async openSession(characterId: number): Promise<void> {
    const session = await this.repository.createSession(characterId);
    this.sessionId = session.id;
    this.messages = [];
  }

  async startChat(characterId: number): Promise<ChatSession> {
    const session = await this.repository.createSession(characterId);
    this.sessionId = session.id;
    this.messages = [];
    return session;
  }

  async send(content: string): Promise<void> {
    const list = await this.repository.chat(this.sessionId, content);
    this.messages = [...this.messages, ...list];
    this.billing = await this.repository.billing();
  }

  async createOrder(productId: string): Promise<string> {
    return (await this.repository.order(productId)).order_no;
  }
}
