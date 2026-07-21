import { MomentsRepository } from '../repository/MomentsRepository';
import { isMomentLiked, Moment } from '../model/Models';

@Observed
export class MomentsViewModel {
  moments: Moment[] = [];
  loading: boolean = false;
  error: string = '';
  private page: number = 1;
  private repository: MomentsRepository = new MomentsRepository();

  async load(refresh: boolean = true): Promise<void> {
    if (refresh) {
      this.page = 1;
    }
    this.loading = true;
    try {
      const result = await this.repository.feed(this.page);
      this.moments = refresh ? (result.items || []) : [...this.moments, ...(result.items || [])];
    } catch (error) {
      this.error = error instanceof Error ? error.message : '加载失败';
    } finally {
      this.loading = false;
    }
  }

  async loadFeed(refresh: boolean = true): Promise<void> {
    await this.load(refresh);
  }

  async loadMine(): Promise<void> {
    this.loading = true;
    try {
      this.moments = (await this.repository.mine()).items || [];
    } finally {
      this.loading = false;
    }
  }

  async loadLikes(): Promise<void> {
    this.loading = true;
    try {
      this.moments = (await this.repository.likes()).items || [];
    } finally {
      this.loading = false;
    }
  }

  async loadComments(): Promise<void> {
    this.loading = true;
    try {
      this.moments = (await this.repository.comments()).items || [];
    } finally {
      this.loading = false;
    }
  }

  async next(): Promise<void> {
    this.page++;
    await this.load(false);
  }

  async like(index: number): Promise<void> {
    const item = this.moments[index];
    await this.repository.like(item.id);
    const liked = !isMomentLiked(item);
    item.is_liked = liked ? 1 : 0;
    item.like_count = Math.max(0, (item.like_count || 0) + (liked ? 1 : -1));
    this.moments = [...this.moments];
  }

  post(content: string, visibility: string = 'friends'): Promise<Moment> {
    return this.repository.post(content, visibility);
  }
}
