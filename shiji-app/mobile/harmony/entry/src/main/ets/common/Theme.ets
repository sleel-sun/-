// 设计 token：颜色、间距、圆角、字号。与 Web / Android / iOS 的 Theme 对齐。
// 双主题：浅色「清岚」（默认）与深色「夜岚」，色值与 Web styles.css 的 :root / :root[data-theme="dark"] 一致。
export const THEME_KEY = 'theme';
export const THEME_LIGHT = 'light';
export const THEME_DARK = 'dark';

// 品牌标识（logo 方印）在两套主题下都保持常量，深色不反色，与 Web 的 --brand-* 一致。
export const BRAND_GREEN = '#4a7663';
export const BRAND_PAPER = '#fffefb';
export const BRAND_RED = '#c88061';

export interface Palette {
  bg: string;
  surface: string;
  bgSoft: string;
  ink: string;
  inkSoft: string;
  muted: string;
  muted2: string;
  line: string;
  lineStrong: string;
  primary: string;
  primarySoft: string;
  primaryInk: string;
  accent: string;
  accentStrong: string;
  accentSoft: string;
  blue: string;
  blueSoft: string;
  green: string;
  greenSoft: string;
  gold: string;
  goldSoft: string;
  violet: string;
  violetSoft: string;
  red: string;
  redSoft: string;
  hero: string;
  heroSoft: string;
  heroInk: string;
  heroMuted: string;
  scrim: string;
  shadow: string;
}

// 浅色 · 清岚：米白纸面 + 墨绿主色，白天清爽柔和
const LIGHT: Palette = {
  bg: '#f6f9f7',
  surface: '#ffffff',
  bgSoft: '#ebf1ee',
  ink: '#25322c',
  inkSoft: '#4b5b54',
  muted: '#5e6f67',
  muted2: '#8c9c94',
  line: '#1a25322c',
  lineStrong: '#3325322c',
  primary: '#4a7663',
  primarySoft: '#e4efe9',
  primaryInk: '#ffffff',
  accent: '#a86045',
  accentStrong: '#8a4a32',
  accentSoft: '#f6e9e2',
  blue: '#4a7288',
  blueSoft: '#e8f0f4',
  green: '#4b7f62',
  greenSoft: '#e7f1ea',
  gold: '#8a6e3a',
  goldSoft: '#f4eee1',
  violet: '#776a96',
  violetSoft: '#efecf6',
  red: '#a95850',
  redSoft: '#f7e8e5',
  hero: '#edf5f1',
  heroSoft: '#e6f0eb',
  heroInk: '#25322c',
  heroMuted: '#5e6f67',
  scrim: '#66121c18',
  shadow: '#3825322c'
};

// 深色 · 夜岚：低亮墨绿底，夜间专注不刺眼
const DARK: Palette = {
  bg: '#141a17',
  surface: '#1a211e',
  bgSoft: '#1e2622',
  ink: '#e7eee9',
  inkSoft: '#beccc4',
  muted: '#97a8a0',
  muted2: '#788a81',
  line: '#1fe7eee9',
  lineStrong: '#3de7eee9',
  primary: '#8bc0a8',
  primarySoft: '#20322a',
  primaryInk: '#0f211a',
  accent: '#d89a7f',
  accentStrong: '#e4b29a',
  accentSoft: '#33241e',
  blue: '#90b4ca',
  blueSoft: '#1d2a32',
  green: '#8fc2a4',
  greenSoft: '#1e2e25',
  gold: '#cbb17c',
  goldSoft: '#2c271c',
  violet: '#b3a8cc',
  violetSoft: '#272333',
  red: '#de9b91',
  redSoft: '#33211f',
  hero: '#1d2622',
  heroSoft: '#18201d',
  heroInk: '#e7eee9',
  heroMuted: '#97a8a0',
  scrim: '#9e040806',
  shadow: '#66000000'
};

// 只接受 'light' | 'dark'，其余（含 undefined / 旧值）一律回落到浅色
export function normalizeTheme(value: string | undefined): string {
  return value === THEME_DARK ? THEME_DARK : THEME_LIGHT;
}

// 当前全局主题：由 AppStorage 的 'theme' 广播（Store.init / commit / replaceState 写入）
export function currentTheme(): string {
  const stored: string | undefined = AppStorage.get<string>(THEME_KEY);
  return normalizeTheme(stored);
}

export function themeColors(theme?: string): Palette {
  const name: string = theme === undefined ? currentTheme() : normalizeTheme(theme);
  return name === THEME_DARK ? DARK : LIGHT;
}

// 组件内请传 this.theme（@StorageLink('theme')），使颜色随主题切换自动刷新；
// 非组件代码（如 Nav.confirmAction、EntryAbility）可不传参，读取 AppStorage 当前主题。
export function colors(theme?: string): Palette {
  return themeColors(theme);
}

// 间距与圆角
export const SPACE_XS = 4;
export const SPACE_SM = 8;
export const SPACE_MD = 12;
export const SPACE_LG = 16;
export const SPACE_XL = 20;
export const SPACE_XXL = 28;
export const RADIUS_SM = 10;
export const RADIUS_MD = 14;
export const RADIUS_LG = 16;
export const RADIUS_XL = 22;
export const RADIUS_PILL = 999;

// 字号
export const FONT_XS = 11;
export const FONT_SM = 12;
export const FONT_MD = 14;
export const FONT_LG = 16;
export const FONT_XL = 20;
export const FONT_XXL = 26;
export const FONT_HERO = 34;

// 常用「色值 + 透明度」：十六进制 8 位（#AARRGGBB 顺序在 ArkUI 为 #AARRGGBB）
export function alpha(hex: string, percent: number): string {
  const a: number = Math.round(Math.max(0, Math.min(1, percent)) * 255);
  let h: string = a.toString(16).toUpperCase();
  if (h.length < 2) {
    h = '0' + h;
  }
  return '#' + h + hex.replace('#', '');
}
