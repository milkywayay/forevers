import { ApiService } from '../network/ApiService';
import { Prefs } from '../common/Prefs';
import { Moment, PageResult, User } from '../model/Models';
import { RequestBody } from '../network/HttpClient';

interface NicknameUpdateBody {
  nickname: string;
  theme_color?: string;
}

interface NicknameBioUpdateBody {
  nickname: string;
  bio: string;
}

export class ProfileRepository {
  async profile(): Promise<User> {
    return this.load();
  }

  async load(): Promise<User> {
    const user = await ApiService.profile();
    Prefs.setUser(user);
    return user;
  }

  async user(userId: number): Promise<User> {
    return ApiService.user(userId);
  }

  async works(): Promise<PageResult<Moment>> {
    return ApiService.myMoments();
  }

  async likes(): Promise<PageResult<Moment>> {
    return ApiService.myLikes();
  }

  async comments(): Promise<PageResult<Moment>> {
    return ApiService.myComments();
  }

  async update(nickname: string, themeColor?: string): Promise<User> {
    const payload: NicknameUpdateBody = { nickname: nickname };
    if (themeColor) {
      payload.theme_color = themeColor;
    }
    const user = await ApiService.updateProfile(payload as RequestBody);
    Prefs.setUser(user);
    return user;
  }

  async updateNicknameAndBio(nickname: string, bio: string): Promise<User> {
    const payload: NicknameBioUpdateBody = { nickname: nickname, bio: bio };
    const user = await ApiService.updateProfile(payload as RequestBody);
    Prefs.setUser(user);
    return user;
  }

  async deleteAccount(): Promise<void> {
    await ApiService.deleteAccount();
    Prefs.clearAuth();
  }
}
