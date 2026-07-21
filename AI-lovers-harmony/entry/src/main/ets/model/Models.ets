export interface User {
  id: number;
  email?: string;
  nickname?: string;
  username?: string;
  avatar_url?: string;
  bio?: string;
  gender?: string;
}

export interface AuthResponse {
  token: string;
  user: User;
  message?: string;
}

export interface VerifyResult {
  valid: boolean;
  user?: User;
}

export interface Pagination {
  page: number;
  limit: number;
  total: number;
  totalPages?: number;
  hasMore?: boolean;
}

export interface PageResult<T> {
  items: T[];
  pagination?: Pagination;
}

export interface ChatSession {
  id: number;
  title?: string;
  chat_type?: string;
  target_user_id?: number;
  virtual_character_id?: number;
  target_nickname?: string;
  target_avatar?: string;
  virtual_character_name?: string;
  virtual_character_avatar?: string;
  group_name?: string;
  group_avatar?: string;
  last_message?: string;
  unread_count?: number;
}

export interface Message {
  id: number;
  session_id: number;
  sender_id: number;
  content: string;
  message_type?: string;
  file_url?: string;
  created_at: string;
  sender_nickname?: string;
}

export type MessagesResponse = PageResult<Message>;

export interface Moment {
  id: number;
  user_id: number;
  content?: string;
  images?: string[];
  video_url?: string;
  video_thumbnail?: string;
  visibility?: string;
  nickname?: string;
  avatar_url?: string;
  like_count?: number;
  comment_count?: number;
  is_liked?: number | boolean;
  created_at: string;
}

export interface MomentComment {
  id: number;
  moment_id: number;
  user_id: number;
  content: string;
  nickname?: string;
  avatar_url?: string;
  created_at: string;
}

export type FriendshipStatus = 'none' | 'pending' | 'accepted' | 'blocked' | 'self';

export interface Friendship {
  id: number;
  friend_id?: number;
  friend_user_id?: number;
  nickname?: string;
  avatar_url?: string;
  status?: FriendshipStatus;
  created_at?: string;
}

/** 兼容别名 */
export type FriendshipUser = Friendship;

export interface FriendshipStatusResult {
  status: FriendshipStatus;
  can_request?: boolean;
  is_self?: boolean;
}

export interface VirtualCharacter {
  id: number;
  name: string;
  avatar_url?: string;
  personality?: string;
  background_story?: string;
  description?: string;
}

export interface AIBillingStatus {
  free_limit: number;
  used: number;
  credits: number;
  price_cny?: number;
}

export interface PaymentProduct {
  id: string;
  title: string;
  credits: number;
  price_cny: number;
}

export interface PaymentOrder {
  order_no: string;
  channel?: string;
  status?: string;
}

export interface UploadResult {
  url: string;
  type?: string;
}

export function displayName(user?: User): string {
  if (!user) {
    return '用户';
  }
  return user.nickname || user.username || user.email || '用户';
}

export function avatarOf(user?: User): string {
  return user?.avatar_url || '';
}

export function sessionTitle(session: ChatSession): string {
  if (session.title && session.title.length > 0 && session.title !== '新对话') {
    return session.title;
  }
  if (session.chat_type === 'group' && session.group_name) {
    return session.group_name;
  }
  if (session.chat_type === 'virtual' && session.virtual_character_name) {
    return session.virtual_character_name;
  }
  return session.target_nickname || '会话';
}

export function sessionAvatar(session: ChatSession): string {
  if (session.chat_type === 'group') {
    return session.group_avatar || '';
  }
  if (session.chat_type === 'virtual') {
    return session.virtual_character_avatar || '';
  }
  return session.target_avatar || '';
}

export function momentCover(moment: Moment): string {
  if (moment.images && moment.images.length > 0) {
    return moment.images[0];
  }
  return moment.video_thumbnail || moment.video_url || '';
}

export function isMomentLiked(moment: Moment): boolean {
  return moment.is_liked === true || moment.is_liked === 1;
}

export function billingRemaining(status: AIBillingStatus): number {
  return Math.max(0, (status.free_limit - status.used)) + (status.credits || 0);
}

export function friendDisplayName(item: Friendship): string {
  return item.nickname || '好友';
}

export function friendUserId(item: Friendship): number {
  return item.friend_user_id || item.friend_id || item.id;
}
