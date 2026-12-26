/**
 * 轻量 Markdown 解析（对齐 Web 端 src/markdown.js 支持的方言）。
 *
 * 只做「块级拆分 + 行内标记识别」两件事：
 * - parseMarkdown 把笔记正文拆成块模型，块里的 text / items 保留行内 Markdown 原文，
 *   由 UI 用 Text + Span 自行渲染样式；
 * - inlineText 去掉行内标记，输出纯文本（预览、摘要、搜索等场景用）。
 *
 * 不引入任何第三方依赖，解析过程不修改输入。
 */

/** 行内代码占位符使用的控制字符（笔记正文里不会出现）。 */
const PLACEHOLDER_START: string = '\u0000';
const PLACEHOLDER_END: string = '\u0000';

/** 一个 Markdown 块。kind 取值：heading / paragraph / list / quote / code / hr。 */
export interface MdBlock {
  /** 块类型：heading | paragraph | list | quote | code | hr */
  kind: string;
  /** 正文：heading / paragraph 的行内原文；code 为代码内容；quote 为多行文本 */
  text: string;
  /** 标题层级 1–4；其余块为 0 */
  level: number;
  /** 列表是否有序；仅 kind === 'list' 时有意义 */
  ordered: boolean;
  /** 列表项 / 引用行（保留行内 Markdown 原文）；其余块为空数组 */
  items: string[];
  /** 代码块语言标识（截断到 24 字符）；其余块为空串 */
  lang: string;
}

/** 代码围栏起始行：``` 后面可带语言名。 */
const FENCE_OPEN_RE: RegExp = /^\s{0,3}```(.*)$/;
/** 代码围栏结束行。 */
const FENCE_CLOSE_RE: RegExp = /^\s{0,3}```\s*$/;
/** 标题：1–4 个 #，尾部可带 #。 */
const HEADING_RE: RegExp = /^\s{0,3}(#{1,4})\s+(.*?)\s*#*\s*$/;
/** 分隔线：--- / *** / ___（中间可夹空格）。 */
const HR_RE: RegExp = /^\s{0,3}([-*_])(?:\s*\1){2,}\s*$/;
/** 引用行前缀。 */
const QUOTE_RE: RegExp = /^\s{0,3}>\s?/;
/** 无序列表项前缀。 */
const UL_RE: RegExp = /^\s{0,3}[-*+]\s+/;
/** 有序列表项前缀（1. 或 1)）。 */
const OL_RE: RegExp = /^\s{0,3}\d+[.)]\s+/;

/** 构造块对象，避免在多个分支里重复写对象字面量。 */
function makeBlock(
  kind: string,
  text: string,
  level: number,
  ordered: boolean,
  items: string[],
  lang: string
): MdBlock {
  const block: MdBlock = {
    kind: kind,
    text: text,
    level: level,
    ordered: ordered,
    items: items,
    lang: lang
  };
  return block;
}

/** 去掉一行前缀（列表符号 / 引用符号）。 */
function stripPrefix(line: string, pattern: RegExp): string {
  return line.replace(pattern, '');
}

/**
 * 把一段 Markdown 正文解析成块数组。
 * 空行结束当前段落；段落内多行用 '\n' 连接（与 Web 端 <br> 语义一致）。
 */
export function parseMarkdown(content: string): MdBlock[] {
  const source: string = content === null || content === undefined ? '' : String(content);
  const lines: string[] = source.replace(/\r\n?/g, '\n').split('\n');
  const blocks: MdBlock[] = [];
  let paragraph: string[] = [];

  // 把累积的段落刷成一个 paragraph 块
  const flushParagraph = (): void => {
    if (paragraph.length === 0) {
      return;
    }
    blocks.push(makeBlock('paragraph', paragraph.join('\n'), 0, false, [], ''));
    paragraph = [];
  };

  let i: number = 0;
  while (i < lines.length) {
    const line: string = lines[i];

    // 1) 代码块：``` 开始，直到匹配的结束围栏或文末
    const fence = FENCE_OPEN_RE.exec(line);
    if (fence !== null) {
      flushParagraph();
      const lang: string = String(fence[1] === undefined ? '' : fence[1]).trim().slice(0, 24);
      const codeLines: string[] = [];
      i += 1;
      while (i < lines.length && !FENCE_CLOSE_RE.test(lines[i])) {
        codeLines.push(lines[i]);
        i += 1;
      }
      if (i < lines.length) {
        i += 1;
      }
      blocks.push(makeBlock('code', codeLines.join('\n'), 0, false, [], lang));
      continue;
    }

    // 2) 空行：结束当前段落
    if (line.trim() === '') {
      flushParagraph();
      i += 1;
      continue;
    }

    // 3) 标题
    const heading = HEADING_RE.exec(line);
    if (heading !== null) {
      flushParagraph();
      const level: number = String(heading[1]).length;
      blocks.push(makeBlock('heading', String(heading[2] === undefined ? '' : heading[2]), level, false, [], ''));
      i += 1;
      continue;
    }

    // 4) 分隔线
    if (HR_RE.test(line)) {
      flushParagraph();
      blocks.push(makeBlock('hr', '', 0, false, [], ''));
      i += 1;
      continue;
    }

    // 5) 引用：连续的 > 行合并为一个块，每个引用行作为 items 的一项
    if (QUOTE_RE.test(line)) {
      flushParagraph();
      const quoteItems: string[] = [];
      while (i < lines.length && QUOTE_RE.test(lines[i])) {
        quoteItems.push(stripPrefix(lines[i], QUOTE_RE));
        i += 1;
      }
      blocks.push(makeBlock('quote', quoteItems.join('\n'), 0, false, quoteItems, ''));
      continue;
    }

    // 6) 无序列表
    if (UL_RE.test(line)) {
      flushParagraph();
      const items: string[] = [];
      while (i < lines.length && UL_RE.test(lines[i])) {
        items.push(stripPrefix(lines[i], UL_RE));
        i += 1;
      }
      blocks.push(makeBlock('list', '', 0, false, items, ''));
      continue;
    }

    // 7) 有序列表
    if (OL_RE.test(line)) {
      flushParagraph();
      const items: string[] = [];
      while (i < lines.length && OL_RE.test(lines[i])) {
        items.push(stripPrefix(lines[i], OL_RE));
        i += 1;
      }
      blocks.push(makeBlock('list', '', 0, true, items, ''));
      continue;
    }

    // 8) 普通段落行
    paragraph.push(line.trim());
    i += 1;
  }
  flushParagraph();
  return blocks;
}

/**
 * 去掉行内 Markdown 标记，输出纯文本。
 * 支持：`行内代码`、[链接](url)（仅 http/https/mailto，其余保留原文）、**粗体**、__粗体__、
 * ~~删除线~~、*斜体*、_斜体_。
 */
export function inlineText(text: string): string {
  const source: string = text === null || text === undefined ? '' : String(text);
  if (source === '') {
    return '';
  }
  // 先用占位符保护行内代码，避免代码里的 * _ ~ 被误判为强调标记
  const codes: string[] = [];
  let out: string = source.replace(/`([^`\n]+)`/g, (match: string, code: string): string => {
    codes.push(code);
    return `${PLACEHOLDER_START}${codes.length - 1}${PLACEHOLDER_END}`;
  });
  // 链接：只保留可点击的安全协议，标签文字保留
  out = out.replace(/\[([^\]\n]+)\]\(([^)\s]+)\)/g, (match: string, label: string, url: string): string => {
    if (!/^(https?:\/\/|mailto:)/i.test(url)) {
      return match;
    }
    return label;
  });
  // 粗体（** 必须在 * 之前处理，避免 ** 被拆成两个斜体）
  out = out.replace(/\*\*([^*\n]+)\*\*/g, '$1');
  out = out.replace(/__([^_\n]+)__/g, '$1');
  // 删除线
  out = out.replace(/~~([^~\n]+)~~/g, '$1');
  // 斜体：单星号要求左侧不是星号；下划线要求两侧不是单词字符
  out = out.replace(/(^|[^*])\*([^*\n]+)\*/g, '$1$2');
  out = out.replace(/(^|[^_\w])_([^_\n]+)_(?![_\w])/g, '$1$2');
  // 还原行内代码
  out = out.replace(/\u0000(\d+)\u0000/g, (match: string, index: string): string => {
    const idx: number = Number(index);
    if (idx >= 0 && idx < codes.length) {
      return codes[idx];
    }
    return '';
  });
  return out;
}
