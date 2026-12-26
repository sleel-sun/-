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
  bg: '#F7F4EE',
  surface: '#FDFBF7',
  bgSoft: '#EFE9DF',
  ink: '#1F1B16',
  inkSoft: '#4A4238',
  muted: '#5E554A',
  muted2: '#7B7266',
  line: '#1F1F1B16',
  lineStrong: '#3D1F1B16',
  primary: '#1D5648',
  primarySoft: '#E3EBE7',
  primaryInk: '#FDFBF7',
  accent: '#C2402A',
  accentSoft: '#F3E2DC',
  blue: '#355F7D',
  green: '#2F6B4F',
  gold: '#86601F',
  violet: '#5D5476',
  red: '#A3352C',
  hero: '#1D5648',
  heroInk: '#F7F4EE'
};

const DARK: Palette = {
  bg: '#161513',
  surface: '#1C1A18',
  bgSoft: '#242120',
  ink: '#EFE9DE',
  inkSoft: '#C9C1B4',
  muted: '#AAA398',
  muted2: '#8A847A',
  line: '#21EFE9DE',
  lineStrong: '#42EFE9DE',
  primary: '#6FB3A0',
  primarySoft: '#1F2D28',
  primaryInk: '#10201B',
  accent: '#E0684F',
  accentSoft: '#35211C',
  blue: '#8FB3CF',
  green: '#7FB596',
  gold: '#CFA96A',
  violet: '#B3A8CC',
  red: '#E08B80',
  hero: '#1D5648',
  heroInk: '#F7F4EE'
};

// 当前主题色板。读取 AppStorage 的 'isDark'（由 Store.commit / 页面切换主题时写入）。
export function colors(): Palette {
  const dark: boolean = AppStorage.get<boolean>('isDark') ?? false;
  return dark ? DARK : LIGHT;
}

export function isDarkMode(): boolean {
  return AppStorage.get<boolean>('isDark') ?? false;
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
