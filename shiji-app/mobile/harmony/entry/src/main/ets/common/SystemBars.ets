import { window } from '@kit.ArkUI';
import { colors } from './Theme';

// 状态栏 / 导航栏跟随当前主题（读取 AppStorage 的 'theme'）。
// 启动时由 EntryAbility 调用，设置页切换主题后由 Index 的 @Watch 再次调用。
export function applySystemBarProperties(mainWindow: window.Window): void {
  const c = colors();
  mainWindow.setWindowSystemBarProperties({
    statusBarColor: c.bg,
    statusBarContentColor: c.ink,
    navigationBarColor: c.bg,
    navigationBarContentColor: c.ink
  }).catch((e: Error) => {
    console.warn(`[SystemBars] setWindowSystemBarProperties failed: ${e.message}`);
  });
}
