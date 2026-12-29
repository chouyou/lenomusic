import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/**
 * 轻量偏好持久化（@kit.ArkData preferences）。
 * 保存/恢复：音量、当前音源等。
 */
export class SettingsStore {
  private static pref: preferences.Preferences | undefined = undefined;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (SettingsStore.pref === undefined) {
      SettingsStore.pref = await preferences.getPreferences(context, 'leno_settings');
    }
  }

  static async getNumber(key: string, def: number): Promise<number> {
    if (SettingsStore.pref === undefined) {
      return def;
    }
    const v: preferences.ValueType = await SettingsStore.pref.get(key, def);
    return (typeof v === 'number') ? (v as number) : def;
  }

  static async getString(key: string, def: string): Promise<string> {
    if (SettingsStore.pref === undefined) {
      return def;
    }
    const v: preferences.ValueType = await SettingsStore.pref.get(key, def);
    return (typeof v === 'string') ? (v as string) : def;
  }

  static async putNumber(key: string, value: number): Promise<void> {
    if (SettingsStore.pref === undefined) {
      return;
    }
    await SettingsStore.pref.put(key, value);
    await SettingsStore.pref.flush();
  }

  static async putString(key: string, value: string): Promise<void> {
    if (SettingsStore.pref === undefined) {
      return;
    }
    await SettingsStore.pref.put(key, value);
    await SettingsStore.pref.flush();
  }
}