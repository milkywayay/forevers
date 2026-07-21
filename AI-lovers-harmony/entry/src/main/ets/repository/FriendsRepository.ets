import { ApiService } from '../network/ApiService';
import { Friendship, FriendshipStatusResult, User } from '../model/Models';

export class FriendsRepository {
  list(): Promise<Friendship[]> {
    return ApiService.friendships();
  }

  requests(): Promise<Friendship[]> {
    return ApiService.friendRequests();
  }

  search(keyword: string): Promise<User[]> {
    return ApiService.searchUsers(keyword);
  }

  async request(userId: number): Promise<void> {
    await ApiService.requestFriend(userId);
  }

  async accept(userId: number): Promise<void> {
    await ApiService.acceptFriend(userId);
  }

  async reject(userId: number): Promise<void> {
    await ApiService.rejectFriend(userId);
  }

  status(userId: number): Promise<FriendshipStatusResult> {
    return ApiService.friendshipStatus(userId);
  }
}
