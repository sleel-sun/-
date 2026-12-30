import { Nav, Route, Routes, confirmAction } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_SM, RADIUS_MD,
  FONT_XS, FONT_SM, FONT_MD, FONT_LG, FONT_XL, FONT_XXL
} from '../common/Theme';
import {
  Icon, PageHeader, SectionTitle, Card, Pill, EmptyState, PrimaryButton, GhostButton, LineDivider
} from '../common/Components';
import { Store } from '../core/Store';
import { Note, Project, Attachment } from '../core/Models';
import { pad2 } from '../core/DateUtils';
import { noteCollection, noteWordCount } from '../core/Normalize';
import { parseMarkdown, MdBlock } from '../core/Markdown';

interface InlineToken {
  text: string;
  bold: boolean;
  italic: boolean;
  code: boolean;
  strike: boolean;
}

function plainToken(text: string): InlineToken {
  const token: InlineToken = { text: text, bold: false, italic: false, code: false, strike: false };
  return token;
}

function styledToken(text: string, bold: boolean, italic: boolean, code: boolean, strike: boolean): InlineToken {
  const token: InlineToken = { text: text, bold: bold, italic: italic, code: code, strike: strike };
  return token;
}

// 行内 Markdown → Span 片段：**粗体** / __粗体__ / ~~删除线~~ / `代码` / [文字](链接) / *斜体*
function parseInline(raw: string): InlineToken[] {
  const tokens: InlineToken[] = [];
  const src: string = raw;
  let plain: string = '';
  let i: number = 0;
  while (i < src.length) {
    if (src.startsWith('**', i)) {
      const end: number = src.indexOf('**', i + 2);
      if (end > i + 2) {
        if (plain !== '') {
          tokens.push(plainToken(plain));
          plain = '';
        }
        tokens.push(styledToken(src.substring(i + 2, end), true, false, false, false));
        i = end + 2;
        continue;
      }
    }
    if (src.startsWith('__', i)) {
      const end: number = src.indexOf('__', i + 2);
      if (end > i + 2) {
        if (plain !== '') {
          tokens.push(plainToken(plain));
          plain = '';
        }
        tokens.push(styledToken(src.substring(i + 2, end), true, false, false, false));
        i = end + 2;
        continue;
      }
    }
    if (src.startsWith('~~', i)) {
      const end: number = src.indexOf('~~', i + 2);
      if (end > i + 2) {
        if (plain !== '') {
          tokens.push(plainToken(plain));
          plain = '';
        }
        tokens.push(styledToken(src.substring(i + 2, end), false, false, false, true));
        i = end + 2;
        continue;
      }
    }
    if (src.charAt(i) === '`') {
      const end: number = src.indexOf('`', i + 1);
      if (end > i + 1) {
        if (plain !== '') {
          tokens.push(plainToken(plain));
          plain = '';
        }
        tokens.push(styledToken(src.substring(i + 1, end), false, false, true, false));
        i = end + 1;
        continue;
      }
    }
    if (src.charAt(i) === '[') {
      const close: number = src.indexOf(']', i + 1);
      if (close > i + 1 && src.charAt(close + 1) === '(') {
        const paren: number = src.indexOf(')', close + 2);
        if (paren > close + 1) {
          if (plain !== '') {
            tokens.push(plainToken(plain));
            plain = '';
          }
          tokens.push(styledToken(src.substring(i + 1, close), false, false, true, false));
          i = paren + 1;
          continue;
        }
      }
    }
    if (src.charAt(i) === '*') {
      const end: number = src.indexOf('*', i + 1);
      if (end > i + 1 && src.charAt(end + 1) !== '*') {
        if (plain !== '') {
          tokens.push(plainToken(plain));
          plain = '';
        }
        tokens.push(styledToken(src.substring(i + 1, end), false, true, false, false));
        i = end + 1;
        continue;
      }
    }
    plain += src.charAt(i);
    i += 1;
  }
  if (plain !== '') {
    tokens.push(plainToken(plain));
  }
  if (tokens.length === 0) {
    tokens.push(plainToken(raw));
  }
  return tokens;
}

function noteTimeLabel(millis: number): string {
  const d: Date = new Date(millis);
  if (!Number.isFinite(d.getTime())) {
    return '';
  }
  const now: Date = new Date();
  const hm: string = `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  if (d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() && d.getDate() === now.getDate()) {
    return `今天 ${hm}`;
  }
  const yesterday: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
  if (d.getFullYear() === yesterday.getFullYear() && d.getMonth() === yesterday.getMonth() &&
    d.getDate() === yesterday.getDate()) {
    return `昨天 ${hm}`;
  }
  if (d.getFullYear() === now.getFullYear()) {
    return `${d.getMonth() + 1}月${d.getDate()}日`;
  }
  return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
}

function sizeLabel(size: number): string {
  if (size <= 0) {
    return '大小未知';
  }
  if (size < 1024) {
    return `${size} B`;
  }
  if (size < 1024 * 1024) {
    return `${(size / 1024).toFixed(1)} KB`;
  }
  return `${(size / 1024 / 1024).toFixed(1)} MB`;
}

@Component
export struct NoteDetailPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop noteId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  private note(): Note | null {
    const list: Note[] = Store.state.notes;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.noteId) {
        return list[i];
      }
    }
    return null;
  }

  private collectionLabel(): string {
    const item: Note | null = this.note();
    return item === null ? '' : noteCollection(item);
  }

  private projectName(id: string): string {
    if (id === '') {
      return '';
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return list[i].name;
      }
    }
    return '';
  }

  private headingSize(level: number): number {
    if (level <= 1) {
      return FONT_XL;
    }
    if (level === 2) {
      return FONT_LG;
    }
    return FONT_MD;
  }

  private openEdit(): void {
    Nav.push(new Route(Routes.noteEdit, this.noteId));
  }

  private togglePin(): void {
    const item: Note | null = this.note();
    if (item === null) {
      return;
    }
    Store.toggleNotePin(item.id);
    Nav.toast(item.pinned ? `已取消置顶「${item.title}」` : `已置顶「${item.title}」`);
  }

  private async removeNote(): Promise<void> {
    const item: Note | null = this.note();
    if (item === null) {
      return;
    }
    const ok: boolean = await confirmAction('删除笔记？', `「${item.title}」将被永久删除，操作无法撤销。`, '删除');
    if (!ok) {
      return;
    }
    Store.deleteNote(item.id);
    Nav.toast('笔记已删除');
    Nav.back();
  }

  @Builder
  richText(raw: string, size: number, bold: boolean, color: string, lineHeight: number) {
    Text() {
      ForEach(parseInline(raw), (token: InlineToken, index: number) => {
        Span(token.text)
          .fontSize(size)
          .fontWeight(token.bold || bold ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(token.italic ? FontStyle.Italic : FontStyle.Normal)
          .fontColor(token.code ? colors(this.theme).accent : color)
          .decoration({ type: token.strike ? TextDecorationType.LineThrough : TextDecorationType.None })
      }, (token: InlineToken, index: number) => `${index}-${token.bold ? 'b' : ''}${token.italic ? 'i' : ''}${token.code ? 'c' : ''}${token.strike ? 's' : ''}-${token.text}`)
    }
    .width('100%')
    .fontSize(size)
    .fontColor(color)
    .lineHeight(lineHeight)
  }

  @Builder
  blockView(block: MdBlock) {
    if (block.kind === 'heading') {
      Column() {
        this.richText(block.text, this.headingSize(block.level), true, colors(this.theme).ink, this.headingSize(block.level) + 10)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: SPACE_MD, bottom: SPACE_XS })
    } else if (block.kind === 'list') {
      Column() {
        ForEach(block.items, (item: string, index: number) => {
          Row() {
            Text(block.ordered ? `${index + 1}.` : '•')
              .fontSize(FONT_MD)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).primary)
              .width(24)
            Column() {
              this.richText(item, FONT_MD, false, colors(this.theme).inkSoft, FONT_MD + 10)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ bottom: SPACE_XS })
        }, (item: string, index: number) => `${index}-${item}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: SPACE_XS, bottom: SPACE_XS })
    } else if (block.kind === 'quote') {
      Column() {
        ForEach(block.items, (item: string, index: number) => {
          Column() {
            this.richText(item, FONT_MD, false, colors(this.theme).muted, FONT_MD + 10)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ bottom: SPACE_XS })
        }, (item: string, index: number) => `${index}-${item}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: SPACE_MD, top: SPACE_XS, bottom: SPACE_XS })
      .border({ width: { left: 3 }, color: colors(this.theme).primary })
      .margin({ top: SPACE_SM, bottom: SPACE_SM })
    } else if (block.kind === 'code') {
      Column() {
        if (block.lang !== '') {
          Text(block.lang)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .margin({ bottom: SPACE_XS })
        }
        Text(block.text)
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).inkSoft)
          .fontFamily('monospace')
          .lineHeight(FONT_SM + 8)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(SPACE_MD)
      .backgroundColor(colors(this.theme).bgSoft)
      .borderRadius(RADIUS_MD)
      .margin({ top: SPACE_SM, bottom: SPACE_SM })
    } else if (block.kind === 'hr') {
      LineDivider({ inset: 0 })
        .margin({ top: SPACE_MD, bottom: SPACE_MD })
    } else {
      Column() {
        this.richText(block.text, FONT_MD, false, colors(this.theme).inkSoft, FONT_MD + 10)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: SPACE_XS, bottom: SPACE_XS })
    }
  }

  @Builder
  attachmentRow(item: Attachment) {
    Row() {
      Stack() {
        Icon({
          name: item.kind === 'image' ? 'image' : 'paperclip',
          iconSize: 16,
          tint: colors(this.theme).primary
        })
      }
      .width(34)
      .height(34)
      .borderRadius(RADIUS_SM)
      .backgroundColor(colors(this.theme).primarySoft)
      .margin({ right: SPACE_MD })

      Column() {
        Text(item.name)
          .fontSize(FONT_MD)
          .fontColor(colors(this.theme).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${item.type !== '' ? item.type : '文件'} · ${sizeLabel(item.size)}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
  }

  @Builder
  noteBody(note: Note) {
    Column() {
      Row() {
        Text(noteCollection(note))
          .fontSize(FONT_XS)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).accent)
        if (note.pinned) {
          Row() {
            Icon({ name: 'pin', iconSize: 12, tint: colors(this.theme).primary })
            Text('置顶')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).primary)
              .margin({ left: 3 })
          }
          .margin({ left: SPACE_SM })
          .alignItems(VerticalAlign.Center)
        }
        Blank()
        Text(note.pinned ? '取消置顶' : '置顶')
          .fontSize(FONT_SM)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).primary)
          .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
          .onClick(() => this.togglePin())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(note.title)
        .fontSize(FONT_XXL)
        .fontWeight(FontWeight.Bold)
        .fontColor(colors(this.theme).ink)
        .margin({ top: SPACE_MD })

      if (this.projectName(note.projectId) !== '' || note.tags.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.projectName(note.projectId) !== '') {
            Pill({
              text: this.projectName(note.projectId),
              tint: colors(this.theme).primary,
              bg: colors(this.theme).primarySoft
            })
              .margin({ right: SPACE_SM, top: SPACE_SM })
          }
          ForEach(note.tags, (item: string) => {
            Pill({ text: `#${item}`, tint: colors(this.theme).inkSoft, bg: colors(this.theme).bgSoft })
              .margin({ right: SPACE_SM, top: SPACE_SM })
          }, (item: string) => `${note.id}-${item}`)
        }
        .width('100%')
        .margin({ top: SPACE_XS })
      }

      Text(`创建于 ${noteTimeLabel(note.createdAt)} · 更新于 ${noteTimeLabel(note.updatedAt)} · ${noteWordCount(note)} 字`)
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .margin({ top: SPACE_MD })

      LineDivider({ inset: 0 })
        .margin({ top: SPACE_MD, bottom: SPACE_MD })

      if (note.content.trim() === '') {
        Column() {
          Text('这篇笔记还没有正文')
            .fontSize(FONT_LG)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).ink)
          Text('点右上角的铅笔，或者下面的「编辑笔记」，把想到的先记下来。')
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .textAlign(TextAlign.Center)
            .margin({ top: SPACE_XS })
        }
        .width('100%')
        .padding({ top: SPACE_LG, bottom: SPACE_LG })
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          ForEach(parseMarkdown(note.content), (block: MdBlock, index: number) => {
            this.blockView(block)
          }, (block: MdBlock, index: number) => `${index}-${block.kind}-${block.text.length}-${block.items.length}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      if (note.attachments.length > 0) {
        Column() {
          SectionTitle({ text: `附件 (${note.attachments.length})` })
          Card({ cardPadding: SPACE_LG }) {
            Column() {
              ForEach(note.attachments, (item: Attachment, index: number) => {
                Column() {
                  this.attachmentRow(item)
                  if (index < note.attachments.length - 1) {
                    LineDivider({ inset: 0 })
                  }
                }
                .width('100%')
              }, (item: Attachment) => `${item.id}-${item.name}`)
            }
            .width('100%')
          }
        }
        .width('100%')
        .margin({ top: SPACE_XL })
      }

      Row({ space: SPACE_MD }) {
        Column() {
          GhostButton({
            text: '删除',
            danger: true,
            onTap: () => {
              this.removeNote();
            }
          })
        }
        .layoutWeight(1)

        Column() {
          PrimaryButton({
            text: '编辑笔记',
            onTap: () => this.openEdit()
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: SPACE_XL })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      PageHeader({
        title: '笔记',
        subtitle: this.collectionLabel(),
        rightIcon: 'pencil',
        onRight: () => this.openEdit()
      })

      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            if (this.note() === null) {
              EmptyState({
                icon: 'file-text',
                title: '笔记不存在',
                hint: '它可能已经被删除，回到知识库看看别的笔记。',
                actionText: '返回知识库',
                onAction: () => Nav.back()
              })
            } else {
              this.noteBody(this.note() as Note)
            }
          }
        }
        .width('100%')
        .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_SM, bottom: SPACE_XXL })
        .alignItems(HorizontalAlign.Start)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
