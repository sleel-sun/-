'use strict';

// 预加载脚本（sandbox: true）。
// 通过 contextBridge 暴露 window.ShijiDesktop：
//   - onCommand(callback)：菜单栏「新建日程 / 记一笔」命令回调，返回取消订阅函数
//   - getInfo()：读取 { shell, version, platform, isPackaged }
// 兼容两条渲染层写法：window.ShijiDesktop.onCommand(fn) 或 window.addEventListener('shiji:command', e => e.detail.command)，
// 二选一即可（两条都注册会各收到一次）。

const { contextBridge, ipcRenderer } = require('electron');

const listeners = new Set();
const queue = [];

function dispatchToPage(command) {
  try {
    window.dispatchEvent(new CustomEvent('shiji:command', { detail: { command } }));
  } catch {
    // 页面尚未就绪时忽略，队列会在 DOMContentLoaded 后补发。
  }
}

function deliver(command) {
  if (typeof command !== 'string' || !command) return;
  if (listeners.size > 0) {
    for (const callback of [...listeners]) {
      try {
        callback(command);
      } catch (err) {
        console.error('[shiji] onCommand 回调异常：', err);
      }
    }
    return;
  }
  queue.push(command);
  dispatchToPage(command);
}

function flushQueueToDom() {
  if (listeners.size > 0 || queue.length === 0) return;
  for (const command of [...queue]) dispatchToPage(command);
}

ipcRenderer.on('shiji:command', (_event, command) => deliver(command));

// 查询参数回落：主进程在导航时可能把命令带在 ?command= 上。
try {
  const initial = new URLSearchParams(window.location.search).get('command');
  if (initial) deliver(initial);
} catch {
  // ignore
}

if (document.readyState === 'loading') {
  window.addEventListener('DOMContentLoaded', flushQueueToDom, { once: true });
} else {
  setTimeout(flushQueueToDom, 0);
}

contextBridge.exposeInMainWorld('ShijiDesktop', {
  isDesktop: true,
  platform: process.platform,
  onCommand(callback) {
    if (typeof callback !== 'function') {
      throw new TypeError('ShijiDesktop.onCommand 需要一个函数');
    }
    listeners.add(callback);
    if (queue.length > 0 && listeners.size > 0) {
      const pending = queue.splice(0);
      for (const command of pending) {
        try {
          callback(command);
        } catch (err) {
          console.error('[shiji] onCommand 回调异常：', err);
        }
      }
    }
    return () => {
      listeners.delete(callback);
    };
  },
  getInfo() {
    return ipcRenderer.invoke('shiji:info');
  },
  showWindow() {
    return ipcRenderer.invoke('shiji:show');
  },
  // 桌面图标角标：未处理的提醒数量（0 清除）
  setBadge(count) {
    return ipcRenderer.invoke('shiji:badge', count);
  },
});
