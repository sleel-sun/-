// 手机端底部导航：结构渲染 + 选中项液珠滑块。
//
// 这里只负责 DOM；定位与外观统一在 styles.css 末尾「Mobile bottom navigation」段
// （真机窄屏 fixed 在视口底部，桌面手机壳预览 absolute 在壳内底部）。
import { icon } from './icons.js';

// 底栏固定 6 个视图标签，末尾是「设置」按钮（打开设置弹窗，不是路由）。
const TABS = [
  { view: 'overview', label: '总览', iconName: 'dashboard' },
  { view: 'calendar', label: '日历', iconName: 'calendar' },
  { view: 'projects', label: '项目', iconName: 'folder' },
  { view: 'ledger', label: '账本', iconName: 'wallet' },
  { view: 'knowledge', label: '知识', iconName: 'book-open' },
  { view: 'assistant', label: '助手', iconName: 'sparkles' },
];

/**
 * 渲染底栏内部 HTML：6 个标签 + 设置按钮；activeView 对应的标签带 active 与 aria-current。
 * @param {string} activeView 当前路由 view
 * @returns {string}
 */
export function renderMobileNav(activeView) {
  const tabs = TABS.map((tab) => {
    const active = tab.view === activeView;
    return `<a class="mobile-link${active ? ' active' : ''}" href="#${tab.view}"${
      active ? ' aria-current="page"' : ''
    }>${icon(tab.iconName, 20)}<span>${tab.label}</span></a>`;
  }).join('');
  const settings = `<button class="mobile-link" type="button" data-action="open-settings">${icon(
    'sliders',
    20,
  )}<span>设置</span></button>`;
  return `${tabs}${settings}`;
}

function prefersReducedMotion() {
  return Boolean(globalThis.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches);
}

let dropletState = null;

/**
 * 让 .nav-droplet 滑块对齐当前 active 标签；间距变化时隔一次拉伸再回弹。
 * 需在底栏已渲染进 DOM 且布局稳定后调用；窗口尺寸变化时传 false 直接落位。
 * @param {boolean} [animate=true]
 */
export function syncNavDroplet(animate = true) {
  const nav = document.querySelector('#mobileNav');
  if (!nav) return;
  let thumb = nav.querySelector('.nav-droplet');
  const active = nav.querySelector('.mobile-link.active');
  if (!active) {
    if (thumb) thumb.remove();
    dropletState = null;
    return;
  }
  if (!thumb) {
    thumb = document.createElement('span');
    thumb.className = 'nav-droplet';
    thumb.setAttribute('aria-hidden', 'true');
    nav.prepend(thumb);
  }
  const navRect = nav.getBoundingClientRect();
  const rect = active.getBoundingClientRect();
  if (!navRect.width || !rect.width) return;

  const x = rect.left - navRect.left;
  const y = rect.top - navRect.top;
  const prev = dropletState;
  thumb.style.width = `${rect.width}px`;
  thumb.style.height = `${rect.height}px`;
  thumb.style.transform = `translate3d(${x}px, ${y}px, 0) scale(1, 1)`;
  dropletState = { x, y, w: rect.width, h: rect.height };

  if (!prev || !animate || prefersReducedMotion() || Math.abs(prev.x - x) < 1) return;

  const dx = x - prev.x;
  const stretch = Math.min(0.34, (Math.abs(dx) / Math.max(1, rect.width)) * 0.22);
  const squash = 1 / Math.sqrt(1 + stretch);
  thumb.animate(
    [
      { transform: `translate3d(${prev.x}px, ${prev.y}px, 0) scale(0.94, 1.12)` },
      {
        transform: `translate3d(${x}px, ${y}px, 0) scale(${(1 + stretch).toFixed(3)}, ${squash.toFixed(3)})`,
        offset: 0.58,
      },
      {
        transform: `translate3d(${x}px, ${y}px, 0) scale(${(1 - stretch * 0.25).toFixed(3)}, ${(
          1 +
          stretch * 0.12
        ).toFixed(3)})`,
        offset: 0.82,
      },
      { transform: `translate3d(${x}px, ${y}px, 0) scale(1, 1)` },
    ],
    { duration: 360, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' },
  );
}
