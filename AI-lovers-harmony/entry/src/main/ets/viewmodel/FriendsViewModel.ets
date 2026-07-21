import { FriendsRepository } from '../repository/FriendsRepository';
import { Friendship, User } from '../model/Models';

@Observed
export class FriendsViewModel {
  friends: Friendship[] = [];
  requests: Friendship[] = [];
  searchResults: User[] = [];
  loading: boolean = false;
  private repository: FriendsRepository = new FriendsRepository();

  async load(): Promise<void> {
    this.loading = true;
    try {
      this.friends = await this.repository.list();
      this.requests = await this.repository.requests();
    } finally {
      this.loading = false;
    }
  }

  async search(keyword: string): Promise<void> {
    this.searchResults = keyword.length >= 1 ? await this.repository.search(keyword) : [];
  }

  async add(userId: number): Promise<void> {
    await this.repository.request(userId);
  }

  async accept(userId: number): Promise<void> {
    await this.repository.accept(userId);
    await this.load();
  }

  async reject(userId: number): Promise<void> {
    await this.repository.reject(userId);
    await this.load();
  }
}
