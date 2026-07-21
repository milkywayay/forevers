import { Prefs } from './Prefs';

@Observed
export class AppLanguageStore {
  language: string = Prefs.getLanguage();

  text(key: string): string {
    const table: Record<string, string> = this.language === 'en' ? this.enTable() : this.zhTable();
    return table[key] || key;
  }

  toggle(): void {
    this.language = this.language === 'zh' ? 'en' : 'zh';
    Prefs.setLanguage(this.language);
  }

  private zhTable(): Record<string, string> {
    return {
      'chat': '聊天',
      'moments': '朋友圈',
      'ai': 'AI角色',
      'profile': '我的',
      'login': '登录',
      'register': '注册',
      'email': '邮箱',
      'password': '密码',
      'code': '验证码',
      'sendCode': '发送验证码',
      'forgot': '忘记密码',
      'agree': '我已阅读并同意隐私政策',
      'logout': '退出登录',
      'loading': '加载中…',
      'empty': '暂无内容',
      'send': '发送',
      'post': '发布',
      'friends': '好友',
      'settings': '设置',
      'save': '保存',
      'search': '搜索',
      'remaining': '剩余次数',
      'recharge': '充值',
      'create': '创建角色',
      'public': '公开',
      'friendsOnly': '好友可见'
    };
  }

  private enTable(): Record<string, string> {
    return {
      'chat': 'Chats',
      'moments': 'Moments',
      'ai': 'AI',
      'profile': 'Me',
      'login': 'Log in',
      'register': 'Register',
      'email': 'Email',
      'password': 'Password',
      'code': 'Code',
      'sendCode': 'Send code',
      'forgot': 'Forgot password',
      'agree': 'I agree to the Privacy Policy',
      'logout': 'Log out',
      'loading': 'Loading…',
      'empty': 'Nothing here',
      'send': 'Send',
      'post': 'Post',
      'friends': 'Friends',
      'settings': 'Settings',
      'save': 'Save',
      'search': 'Search',
      'remaining': 'Remaining',
      'recharge': 'Recharge',
      'create': 'Create character',
      'public': 'Public',
      'friendsOnly': 'Friends'
    };
  }
}

export const languageStore: AppLanguageStore = new AppLanguageStore();
