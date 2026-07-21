import { HttpClient, MultipartFile, RequestBody } from './HttpClient';
import {
  AIBillingStatus, AuthResponse, ChatSession, Friendship, FriendshipStatusResult, Message, Moment,
  MomentComment, PageResult, Pagination, PaymentOrder, PaymentProduct, UploadResult, User,
  VerifyResult, VirtualCharacter
} from '../model/Models';
import { languageStore } from '../common/L10n';

interface SessionsWrap { sessions?: ChatSession[]; session?: ChatSession }
interface MessagesWrap { messages?: Message[]; message?: Message; pagination?: Pagination }
interface MomentsWrap { moments?: Moment[]; moment?: Moment; pagination?: Pagination }
interface CommentsWrap { comments?: MomentComment[]; comment?: MomentComment }
interface FriendsWrap { friends?: Friendship[]; requests?: Friendship[] }
interface CharactersWrap { characters?: VirtualCharacter[]; character?: VirtualCharacter }
interface ProductsWrap { products?: PaymentProduct[] }
interface UsersWrap { users?: User[]; user?: User }
interface UploadWrap { url?: string; file_url?: string; avatar_url?: string }

interface LoginBody { email: string; password: string }
interface RegisterBody { email: string; password: string; code: string; nickname: string }
interface SendCodeBody { email: string; type: string; lang: string }
interface VerifyCodeBody { email: string; code: string }
interface EmailOnlyBody { email: string }
interface EmailLangBody { email: string; lang: string }
interface ResetPasswordBody { email: string; code: string; newPassword: string }
interface DeviceTokenBody { deviceToken: string; platform: string }
interface CreateRealSessionBody { chat_type: string; target_user_id: number }
interface CreateVirtualSessionBody { chat_type: string; virtual_character_id: number }
interface SendMessageBody { content: string; message_type: string; file_url?: string }
interface FriendIdBody { friendId: number }
interface PostMomentBody { content: string; visibility: string }
interface CommentBody { content: string }
interface CreateCharacterBody { name: string; personality: string; background_story: string }
interface AiReplyBody { session_id: number; message: string }
interface CreatePaymentBody { product_id: string; channel: string; platform: string }

export class ApiService {
  static login(email: string, password: string): Promise<AuthResponse> {
    const body: LoginBody = { email: email, password: password };
    return HttpClient.post<AuthResponse>('/auth/login', body as RequestBody);
  }

  static register(email: string, password: string, code: string, nickname: string): Promise<AuthResponse> {
    const body: RegisterBody = {
      email: email,
      password: password,
      code: code,
      nickname: nickname
    };
    return HttpClient.post<AuthResponse>('/auth/register', body as RequestBody);
  }

  static sendCode(email: string): Promise<Object> {
    const body: SendCodeBody = { email: email, type: 'email', lang: languageStore.language === 'en' ? 'en' : 'zh' };
    return HttpClient.post<Object>('/auth/send-code', body as RequestBody);
  }

  static verifyCode(email: string, code: string): Promise<Object> {
    const body: VerifyCodeBody = { email: email, code: code };
    return HttpClient.post<Object>('/auth/verify-code', body as RequestBody);
  }

  static sendResetCode(email: string): Promise<Object> {
    const body: EmailLangBody = { email: email, lang: languageStore.language === 'en' ? 'en' : 'zh' };
    return HttpClient.post<Object>('/auth/forgot-password/send-code', body as RequestBody);
  }

  static resetPassword(email: string, code: string, newPassword: string): Promise<Object> {
    const body: ResetPasswordBody = {
      email: email,
      code: code,
      newPassword: newPassword
    };
    return HttpClient.post<Object>('/auth/forgot-password/reset', body as RequestBody);
  }

  static verify(): Promise<VerifyResult> {
    return HttpClient.get<VerifyResult>('/auth/verify');
  }

  static async profile(): Promise<User> {
    const raw = await HttpClient.get<UsersWrap | User>('/user/profile');
    const wrap = raw as UsersWrap;
    if (wrap.user) {
      return wrap.user;
    }
    return raw as User;
  }

  static async user(userId: number): Promise<User> {
    const raw = await HttpClient.get<UsersWrap | User>(`/user/${userId}`);
    const wrap = raw as UsersWrap;
    if (wrap.user) {
      return wrap.user;
    }
    return raw as User;
  }

  static async updateProfile(body: RequestBody): Promise<User> {
    const raw = await HttpClient.put<UsersWrap | User>('/user/profile', body);
    const wrap = raw as UsersWrap;
    if (wrap.user) {
      return wrap.user;
    }
    return raw as User;
  }

  static async searchUsers(keyword: string): Promise<User[]> {
    const raw = await HttpClient.get<UsersWrap | User[]>(`/user/search?q=${encodeURIComponent(keyword)}`);
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as UsersWrap).users || [];
  }

  static setDeviceToken(token: string): Promise<Object> {
    const body: DeviceTokenBody = { deviceToken: token, platform: 'harmony' };
    return HttpClient.put<Object>('/user/device-token', body as RequestBody);
  }

  static deleteAccount(): Promise<Object> {
    return HttpClient.delete<Object>('/user/account');
  }

  static async sessions(): Promise<ChatSession[]> {
    const raw = await HttpClient.get<SessionsWrap | ChatSession[]>('/chat/sessions');
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as SessionsWrap).sessions || [];
  }

  static async session(id: number): Promise<ChatSession> {
    const raw = await HttpClient.get<SessionsWrap | ChatSession>(`/chat/sessions/${id}`);
    return (raw as SessionsWrap).session || (raw as ChatSession);
  }

  static async createSession(targetUserId: number): Promise<ChatSession> {
    const body: CreateRealSessionBody = {
      chat_type: 'real',
      target_user_id: targetUserId
    };
    const raw = await HttpClient.post<SessionsWrap | ChatSession>('/chat/sessions', body as RequestBody);
    return (raw as SessionsWrap).session || (raw as ChatSession);
  }

  static async createVirtualSession(characterId: number): Promise<ChatSession> {
    const body: CreateVirtualSessionBody = {
      chat_type: 'virtual',
      virtual_character_id: characterId
    };
    const raw = await HttpClient.post<SessionsWrap | ChatSession>('/chat/sessions', body as RequestBody);
    return (raw as SessionsWrap).session || (raw as ChatSession);
  }

  static async messages(id: number, page: number = 1): Promise<PageResult<Message>> {
    const raw = await HttpClient.get<MessagesWrap>(`/chat/sessions/${id}/messages?page=${page}&limit=30`);
    const pageResult: PageResult<Message> = {
      items: raw.messages || [],
      pagination: raw.pagination
    };
    return pageResult;
  }

  static async sendMessage(id: number, content: string, messageType: string = 'text', fileUrl?: string): Promise<Message> {
    const body: SendMessageBody = { content: content, message_type: messageType };
    if (fileUrl) {
      body.file_url = fileUrl;
    }
    const raw = await HttpClient.post<MessagesWrap | Message>(`/chat/sessions/${id}/messages`, body as RequestBody);
    return (raw as MessagesWrap).message || (raw as Message);
  }

  static async friendships(): Promise<Friendship[]> {
    const raw = await HttpClient.get<FriendsWrap | Friendship[]>('/friendship/list');
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as FriendsWrap).friends || [];
  }

  static async friendRequests(): Promise<Friendship[]> {
    const raw = await HttpClient.get<FriendsWrap | Friendship[]>('/friendship/requests');
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as FriendsWrap).requests || (raw as FriendsWrap).friends || [];
  }

  static friendshipStatus(userId: number): Promise<FriendshipStatusResult> {
    return HttpClient.get<FriendshipStatusResult>(`/friendship/status/${userId}`);
  }

  static requestFriend(userId: number): Promise<Object> {
    const body: FriendIdBody = { friendId: userId };
    return HttpClient.post<Object>('/friendship/request', body as RequestBody);
  }

  static acceptFriend(friendId: number): Promise<Object> {
    return HttpClient.post<Object>(`/friendship/accept/${friendId}`);
  }

  static rejectFriend(friendId: number): Promise<Object> {
    return HttpClient.post<Object>(`/friendship/reject/${friendId}`);
  }

  static removeFriend(friendId: number): Promise<Object> {
    return HttpClient.delete<Object>(`/friendship/${friendId}`);
  }

  private static toMomentPage(raw: MomentsWrap): PageResult<Moment> {
    const pageResult: PageResult<Moment> = {
      items: raw.moments || [],
      pagination: raw.pagination
    };
    return pageResult;
  }

  static async momentFeed(page: number = 1): Promise<PageResult<Moment>> {
    return ApiService.toMomentPage(await HttpClient.get<MomentsWrap>(`/moments?page=${page}&limit=20`));
  }

  static async userMoments(userId: number, page: number = 1): Promise<PageResult<Moment>> {
    return ApiService.toMomentPage(await HttpClient.get<MomentsWrap>(`/moments/user/${userId}?page=${page}`));
  }

  static async myMoments(): Promise<PageResult<Moment>> {
    return ApiService.toMomentPage(await HttpClient.get<MomentsWrap>('/moments/mine'));
  }

  static async myLikes(): Promise<PageResult<Moment>> {
    return ApiService.toMomentPage(await HttpClient.get<MomentsWrap>('/moments/my-likes'));
  }

  static async myComments(): Promise<PageResult<Moment>> {
    return ApiService.toMomentPage(await HttpClient.get<MomentsWrap>('/moments/my-comments'));
  }

  static async postMoment(content: string, visibility: string = 'friends'): Promise<Moment> {
    const body: PostMomentBody = { content: content, visibility: visibility };
    const raw = await HttpClient.post<MomentsWrap | Moment>('/moments', body as RequestBody);
    return (raw as MomentsWrap).moment || (raw as Moment);
  }

  static likeMoment(id: number): Promise<Object> {
    return HttpClient.post<Object>(`/moments/${id}/like`);
  }

  static async comments(id: number): Promise<MomentComment[]> {
    const raw = await HttpClient.get<CommentsWrap | MomentComment[]>(`/moments/${id}/comments`);
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as CommentsWrap).comments || [];
  }

  static async comment(id: number, content: string): Promise<MomentComment> {
    const body: CommentBody = { content: content };
    const raw = await HttpClient.post<CommentsWrap | MomentComment>(`/moments/${id}/comments`, body as RequestBody);
    return (raw as CommentsWrap).comment || (raw as MomentComment);
  }

  static async characters(): Promise<VirtualCharacter[]> {
    const raw = await HttpClient.get<CharactersWrap | VirtualCharacter[]>('/ai/virtual-characters');
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as CharactersWrap).characters || [];
  }

  static async createCharacter(name: string, personality: string, description: string): Promise<VirtualCharacter> {
    const body: CreateCharacterBody = {
      name: name,
      personality: personality,
      background_story: description
    };
    const raw = await HttpClient.post<CharactersWrap | VirtualCharacter>('/ai/virtual-characters', body as RequestBody);
    return (raw as CharactersWrap).character || (raw as VirtualCharacter);
  }

  static deleteCharacter(id: number): Promise<Object> {
    return HttpClient.delete<Object>(`/ai/virtual-characters/${id}`);
  }

  static aiBilling(): Promise<AIBillingStatus> {
    return HttpClient.get<AIBillingStatus>('/ai/billing-status');
  }

  static async aiReply(sessionId: number, message: string): Promise<Message> {
    const body: AiReplyBody = { session_id: sessionId, message: message };
    const raw = await HttpClient.post<MessagesWrap | Message>('/ai/generate-reply', body as RequestBody);
    return (raw as MessagesWrap).message || (raw as Message);
  }

  static async upload(file: MultipartFile, kind: string): Promise<UploadResult> {
    const raw = await HttpClient.upload<UploadWrap>(`/upload/${kind}`, file);
    const result: UploadResult = {
      url: raw.url || raw.file_url || raw.avatar_url || '',
      type: kind
    };
    return result;
  }

  static async paymentProducts(): Promise<PaymentProduct[]> {
    const raw = await HttpClient.get<ProductsWrap | PaymentProduct[]>('/payment/products');
    if (Array.isArray(raw)) {
      return raw;
    }
    return (raw as ProductsWrap).products || [];
  }

  static createPayment(productId: string, channel: string = 'alipay'): Promise<PaymentOrder> {
    const body: CreatePaymentBody = {
      product_id: productId,
      channel: channel,
      platform: 'harmony'
    };
    return HttpClient.post<PaymentOrder>('/payment/create', body as RequestBody);
  }

  static paymentOrder(orderNo: string): Promise<PaymentOrder> {
    return HttpClient.get<PaymentOrder>(`/payment/orders/${encodeURIComponent(orderNo)}`);
  }
}
