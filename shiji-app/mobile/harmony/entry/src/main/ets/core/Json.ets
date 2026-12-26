// 动态 JSON 读取助手。
// ArkTS 禁止 any / unknown / 索引签名，也不允许对 interface 做下标访问；
// 解析后的动态对象统一先 as Object，再通过本文件的助手按 key 读取。

// 把动态值当作普通对象（Record）读取；数组、原始值、null 都返回 null。
export function asRecord(value: Object | null | undefined): Record<string, Object> | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (typeof value !== 'object') {
    return null;
  }
  if (Array.isArray(value)) {
    return null;
  }
  return value as Record<string, Object>;
}

// 把动态值当作数组读取；非数组返回空数组。
export function asArray(value: Object | null | undefined): Object[] {
  if (value === null || value === undefined) {
    return [];
  }
  if (!Array.isArray(value)) {
    return [];
  }
  return value as Object[];
}

// 读取字符串：字符串原样返回；数字/布尔转成字符串；其余返回 fallback。
export function asString(value: Object | null | undefined, fallback: string = ''): string {
  if (value === null || value === undefined) {
    return fallback;
  }
  if (typeof value === 'string') {
    return value as string;
  }
  if (typeof value === 'number') {
    return (value as number).toString();
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 'true' : 'false';
  }
  return fallback;
}

// 读取数字：null / undefined 返回 fallback；空串按 JS Number('') 视为 0；
// 非法字符串返回 fallback；布尔按 1/0 处理。
export function asNumber(value: Object | null | undefined, fallback: number = 0): number {
  if (value === null || value === undefined) {
    return fallback;
  }
  if (typeof value === 'number') {
    return value as number;
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 1 : 0;
  }
  if (typeof value === 'string') {
    const text = (value as string).trim();
    if (text === '') {
      return 0;
    }
    const parsed: number = Number(text);
    return Number.isNaN(parsed) ? fallback : parsed;
  }
  return fallback;
}

// 读取数字，缺失或非法时返回 NaN（对齐 JS 的 Number(...) 语义，供时间戳/坐标校验使用）。
export function asNumberOrNaN(value: Object | null | undefined): number {
  if (value === null || value === undefined) {
    return NaN;
  }
  if (typeof value === 'number') {
    return value as number;
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 1 : 0;
  }
  if (typeof value === 'string') {
    const text = (value as string).trim();
    if (text === '') {
      return 0;
    }
    return Number(text);
  }
  return NaN;
}

// 读取布尔：null / undefined 返回 fallback；数字非 0、非空字符串为 true。
export function asBool(value: Object | null | undefined, fallback: boolean = false): boolean {
  if (value === null || value === undefined) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  if (typeof value === 'number') {
    return (value as number) !== 0;
  }
  if (typeof value === 'string') {
    return (value as string).length > 0;
  }
  return fallback;
}

// 读取对象的某个子对象字段。
export function rec(source: Record<string, Object> | null, key: string): Record<string, Object> | null {
  if (source === null) {
    return null;
  }
  return asRecord(source[key]);
}

// 读取对象的某个数组字段。
export function arr(source: Record<string, Object> | null, key: string): Object[] {
  if (source === null) {
    return [];
  }
  return asArray(source[key]);
}

// 读取对象的某个字符串字段。
export function str(source: Record<string, Object> | null, key: string, fallback: string = ''): string {
  if (source === null) {
    return fallback;
  }
  return asString(source[key], fallback);
}

// 读取对象的某个数字字段。
export function num(source: Record<string, Object> | null, key: string, fallback: number = 0): number {
  if (source === null) {
    return fallback;
  }
  return asNumber(source[key], fallback);
}

// 读取对象的某个布尔字段。
export function bool(source: Record<string, Object> | null, key: string, fallback: boolean = false): boolean {
  if (source === null) {
    return fallback;
  }
  return asBool(source[key], fallback);
}

// 判断对象里是否存在某个 key（区分「缺失」与「显式 null」）。
export function hasKey<T>(source: Record<string, T> | null, key: string): boolean {
  if (source === null) {
    return false;
  }
  const value: T | undefined = source[key];
  return value !== undefined;
}

// 解析 JSON 文本为对象；解析失败或顶层不是对象时返回 null。
export function parseJsonObject(text: string): Record<string, Object> | null {
  if (text.length === 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(text) as Object;
    return asRecord(parsed);
  } catch (e) {
    return null;
  }
}

// 序列化为 JSON 文本；失败时返回空串。
export function stringify(value: Object): string {
  try {
    return JSON.stringify(value);
  } catch (e) {
    return '';
  }
}
