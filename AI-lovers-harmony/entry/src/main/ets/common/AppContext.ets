import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export class AppContext {
  private static abilityContext: common.UIAbilityContext | null = null;

  static initialize(ctx: common.UIAbilityContext): void {
    AppContext.abilityContext = ctx;
  }

  static setContext(ctx: common.UIAbilityContext): void {
    AppContext.initialize(ctx);
  }

  static getContext(): common.UIAbilityContext {
    if (!AppContext.abilityContext) {
      throw new Error('UIAbilityContext not initialized');
    }
    return AppContext.abilityContext;
  }

  static hasContext(): boolean {
    return AppContext.abilityContext !== null;
  }

  static getPreferences(name: string = 'vanishword_prefs'): preferences.Preferences {
    return preferences.getPreferencesSync(AppContext.getContext(), { name: name });
  }
}
