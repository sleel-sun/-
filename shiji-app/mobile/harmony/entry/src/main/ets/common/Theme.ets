// 设计 token：颜色、间距、圆角、字号。与 Web / Android / iOS 的 Theme 对齐。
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
  accentSoft: string;
  blue: string;
  green: string;
  gold: string;
  violet: string;
  red: string;
  hero: string;
  heroInk: string;
}

const LIGHT: Palette = {
  bg: '#F6F1EA',
  surface: '#FFFDF9',
  bgSoft: '#EBE2D6',
  ink: '#2E231A',
  inkSoft: '#56483B',
  muted: '#6E5E50',
  muted2: '#8D7C6E',
  line: '#1F2E231A',
  lineStrong: '#3D2E231A',
  primary: '#6B442A',
  primarySoft: '#F0E7DC',
  primaryInk: '#FFFDF9',
  accent: '#B56235',
  accentSoft: '#F5E6D8',
  blue: '#4A708A',
  green: '#4E7A5A',
  gold: '#9A6F2E',
  violet: '#7A667C',
  red: '#A95833',
  hero: '#F8F2E9',
  heroInk: '#2E231A'
};

// 当前主题色板：统一浅色奶油咖啡。
export function colors(): Palette {
  return LIGHT;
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
