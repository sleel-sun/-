import { Want } from '@kit.AbilityKit';

/**
 * 桌面长按图标出现的快捷方式（resources/base/profile/shortcuts_config.json 静态定义）。
 * 每个快捷方式把自己的 kind 放进 want.parameters.shijiShortcut，由 EntryAbility 写进 AppStorage，
 * Index 页面消费后打开对应新建页。
 */
export class Shortcuts {
  static readonly PARAM: string = 'shijiShortcut';
  static readonly STORE_KEY: string = 'shijiShortcut';
  static readonly EVENT: string = 'event';
  static readonly TX: string = 'tx';
  static readonly PROJECT: string = 'project';
  static readonly NOTE: string = 'note';

  /** 从 Want 里取出快捷方式 kind；普通启动返回空串。 */
  static parse(want: Want): string {
    const params = want.parameters;
    if (params === undefined) {
      return '';
    }
    const value = params[Shortcuts.PARAM];
    return typeof value === 'string' ? value : '';
  }
}
