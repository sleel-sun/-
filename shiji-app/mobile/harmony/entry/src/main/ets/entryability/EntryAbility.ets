import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Store } from '../core/Store';
import { Lunar } from '../core/Lunar';
import { Reminders } from '../core/Reminders';
import { Shortcuts } from '../common/Shortcuts';

const DOMAIN = 0x0001;
const TAG = 'Shiji';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    // 先恢复状态，再初始化农历数据与提醒调度（二者都依赖 filesDir 下的数据文件）
    Store.init(this.context);
    Lunar.init(this.context);
    Reminders.init(this.context);
    this.dispatchShortcut(want);
  }

  // 热启动：App 已在后台/前台时点桌面快捷方式，系统走 onNewWant
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.dispatchShortcut(want);
  }

  // 桌面长按快捷方式：把 kind 放进 AppStorage，Index 页面监听后打开对应的新建页
  private dispatchShortcut(want: Want): void {
    const shortcut: string = Shortcuts.parse(want);
    if (shortcut === '') {
      return;
    }
    AppStorage.setOrCreate<string>(Shortcuts.STORE_KEY, shortcut);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      this.applySystemBar(windowStage);
    });
  }

  // 状态栏 / 导航栏文字颜色跟随主题
  private applySystemBar(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      const dark: boolean = Store.state.settings.theme === 'dark';
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: dark ? '#161513' : '#F7F4EE',
        statusBarContentColor: dark ? '#EFE9DE' : '#1F1B16',
        navigationBarColor: dark ? '#161513' : '#F7F4EE',
        navigationBarContentColor: dark ? '#EFE9DE' : '#1F1B16'
      }).catch((e: Error) => {
        hilog.warn(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}s', e.message);
      });
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'applySystemBar failed: %{public}s', String(e));
    }
  }

  onForeground(): void {
    // 回到前台：先把提醒视为已读（清通知 + 清角标），再重排提醒并把已经到点的补发出来
    Reminders.markAllRead(this.context).then(() => Reminders.refresh(this.context)).catch((e: Error) => {
      hilog.warn(DOMAIN, TAG, 'Reminders.refresh failed: %{public}s', e.message);
    });
  }

  onBackground(): void {
    Store.saveNow();
    // 退到后台：图标角标对齐通知栏里实际还在的提醒数（前台点掉/划掉的通知不再计入）
    Reminders.activeCount().then((count: number) => Reminders.setBadge(count)).catch((e: Error) => {
      hilog.warn(DOMAIN, TAG, 'Reminders.syncBadge failed: %{public}s', e.message);
    });
  }

  onDestroy(): void {
    Store.saveNow();
  }
}
