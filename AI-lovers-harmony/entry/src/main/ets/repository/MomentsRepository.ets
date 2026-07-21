import { ApiService } from '../network/ApiService';
import { Moment, MomentComment, PageResult } from '../model/Models';

export class MomentsRepository {
  feed(page: number): Promise<PageResult<Moment>> {
    return ApiService.momentFeed(page);
  }

  mine(): Promise<PageResult<Moment>> {
    return ApiService.myMoments();
  }

  likes(): Promise<PageResult<Moment>> {
    return ApiService.myLikes();
  }

  comments(): Promise<PageResult<Moment>> {
    return ApiService.myComments();
  }

  post(content: string, visibility: string = 'friends'): Promise<Moment> {
    return ApiService.postMoment(content, visibility);
  }

  async like(id: number): Promise<boolean> {
    await ApiService.likeMoment(id);
    return true;
  }

  comment(id: number, content: string): Promise<MomentComment> {
    return ApiService.comment(id, content);
  }
}
