import { promptAction } from '@kit.ArkUI';
import { colors } from './Theme';

// 路由：name 决定渲染哪个页面，id / extra 为页面参数
export class Route {
  name: string;
  id: string;
  extra: string;

  constructor(name: string, id: string = '', extra: string = '') {
    this.name = name;
    this.id = id;
    this.extra = extra;
  }
}

export class Routes {
  static readonly overview = 'overview';
  static readonly calendar = 'calendar';
  static readonly projects = 'projects';
  static readonly ledger = 'ledger';
  static readonly knowledge = 'knowledge';
  static readonly assistant = 'assistant';
  static readonly settings = 'settings';
  static readonly projectDetail = 'projectDetail';
  static readonly projectEdit = 'projectEdit';
  static readonly taskEdit = 'taskEdit';
  static readonly projectLocation = 'projectLocation';
  static readonly eventEdit = 'eventEdit';
  static readonly transactionEdit = 'transactionEdit';
  static readonly noteDetail = 'noteDetail';
  static readonly noteEdit = 'noteEdit';
  static readonly reimbursement = 'reimbursement';
}

// 简单的栈式导航：Index.ets 绑定监听器后重绘，页面组件只调用 push / back。
export class Nav {
  private static stack: Route[] = [new Route(Routes.overview)];
  private static listener: (() => void) | null = null;

  static bind(listener: () => void): void {
    Nav.listener = listener;
  }

  static snapshot(): Route[] {
    return Nav.stack.slice();
  }

  static current(): Route {
    return Nav.stack[Nav.stack.length - 1];
  }

  static push(route: Route): void {
    Nav.stack.push(route);
    Nav.notify();
  }

  static replace(route: Route): void {
    Nav.stack[Nav.stack.length - 1] = route;
    Nav.notify();
  }

  static back(): void {
    if (Nav.stack.length > 1) {
      Nav.stack.pop();
      Nav.notify();
    }
  }

  // 切换底部 tab：重置到根路由
  static reset(route: Route): void {
    Nav.stack = [route];
    Nav.notify();
  }

  static toast(message: string): void {
    promptAction.showToast({ message: message, duration: 2000 });
  }

  private static notify(): void {
    if (Nav.listener !== null) {
      Nav.listener();
    }
  }
}

// 确认弹窗：返回 true 表示用户点了确认按钮
export async function confirmAction(title: string, message: string, confirmText: string = '确定'): Promise<boolean> {
  const c = colors();
  try {
    const res = await promptAction.showDialog({
      title: title,
      message: message,
      buttons: [
        { text: '取消', color: c.muted },
        { text: confirmText, color: c.accent }
      ]
    });
    return res.index === 1;
  } catch (e) {
    return false;
  }
}
