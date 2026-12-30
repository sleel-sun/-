import { Nav, Route, Routes, confirmAction } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_PILL,
  FONT_XS, FONT_SM, FONT_LG, FONT_XXL
} from '../common/Theme';
import {
  Icon, Card, Pill, EmptyState, LineDivider, Segmented, ChoiceChip, AppTextInput
} from '../common/Components';
import { Store } from '../core/Store';
import { Note, Project, NOTE_SORT_OPTIONS, StatusOption } from '../core/Models';
import { pad2 } from '../core/DateUtils';
import {
  noteCollection, noteExcerpt, noteWordCount, noteCollectionList, noteTagList, noteStats, NoteStats
} from '../core/Normalize';

const NOTE_SORT_LABELS: string[] = NOTE_SORT_OPTIONS.map((item: StatusOption) => item.label);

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

@Component
export struct KnowledgePage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State search: string = '';
  @State collection: string = '';
  @State tag: string = '';
  @State favOnly: boolean = false;
  @State sortIndex: number = 0;

  private notes(): Note[] {
    return Store.state.notes;
  }

  private stats(): NoteStats {
    return noteStats(Store.state.notes);
  }

  private collections(): string[] {
    return noteCollectionList(Store.state.notes);
  }

  private tags(): string[] {
    return noteTagList(Store.state.notes);
  }

  private totalWords(): number {
    const list: Note[] = Store.state.notes;
    let total: number = 0;
    for (let i = 0; i < list.length; i++) {
      total += noteWordCount(list[i]);
    }
    return total;
  }

  private latestUpdated(): number {
    const list: Note[] = Store.state.notes;
    let latest: number = 0;
    for (let i = 0; i < list.length; i++) {
      if (list[i].updatedAt > latest) {
        latest = list[i].updatedAt;
      }
    }
    return latest;
  }

  private subtitle(): string {
    if (this.notes().length === 0) {
      return '把想法、摘录和复盘收进同一个地方，慢慢长成自己的方法。';
    }
    return `已写下 ${this.totalWords()} 字，最近更新于 ${noteTimeLabel(this.latestUpdated())}。`;
  }

  private searchMatch(note: Note): boolean {
    const kw: string = this.search.trim().toLowerCase();
    if (kw === '') {
      return true;
    }
    const hay: string = `${note.title} ${note.content} ${noteCollection(note)} ${note.tags.join(' ')}`.toLowerCase();
    return hay.indexOf(kw) >= 0;
  }

  private filtered(): Note[] {
    const all: Note[] = Store.state.notes;
    const out: Note[] = [];
    for (let i = 0; i < all.length; i++) {
      const note: Note = all[i];
      if (this.collection !== '' && noteCollection(note) !== this.collection) {
        continue;
      }
      if (this.tag !== '' && note.tags.indexOf(this.tag) < 0) {
        continue;
      }
      if (this.favOnly && !note.pinned) {
        continue;
      }
      if (!this.searchMatch(note)) {
        continue;
      }
      out.push(note);
    }
    out.sort((a: Note, b: Note) => {
      if (a.pinned !== b.pinned) {
        return a.pinned ? -1 : 1;
      }
      if (this.sortIndex === 1) {
        return b.createdAt - a.createdAt;
      }
      if (this.sortIndex === 2) {
        return a.title.localeCompare(b.title, 'zh');
      }
      return b.updatedAt - a.updatedAt;
    });
    return out;
  }

  private hasFilter(): boolean {
    return this.search.trim() !== '' || this.collection !== '' || this.tag !== '' || this.favOnly;
  }

  private clearFilter(): void {
    this.search = '';
    this.collection = '';
    this.tag = '';
    this.favOnly = false;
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

  private collectionCount(name: string): number {
    const list: Note[] = Store.state.notes;
    let count: number = 0;
    for (let i = 0; i < list.length; i++) {
      if (noteCollection(list[i]) === name) {
        count += 1;
      }
    }
    return count;
  }

  private openDetail(id: string): void {
    Nav.push(new Route(Routes.noteDetail, id));
  }

  private openCreate(): void {
    Nav.push(new Route(Routes.noteEdit));
  }

  private openEdit(id: string): void {
    Nav.push(new Route(Routes.noteEdit, id));
  }

  private togglePin(note: Note): void {
    Store.toggleNotePin(note.id);
    Nav.toast(note.pinned ? `已取消置顶「${note.title}」` : `已置顶「${note.title}」`);
  }

  private async removeNote(note: Note): Promise<void> {
    const ok: boolean = await confirmAction('删除笔记？', `「${note.title}」将被永久删除，操作无法撤销。`, '删除');
    if (!ok) {
      return;
    }
    Store.deleteNote(note.id);
    Nav.toast('笔记已删除');
  }

  @Builder
  headerRow() {
    Row() {
      Column() {
        Text(`知识库 · ${this.stats().total} 篇笔记`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).accent)
          .fontWeight(FontWeight.Medium)
        Text('知识')
          .fontSize(FONT_XXL)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .margin({ top: 2 })
        Text(this.subtitle())
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .margin({ top: SPACE_XS })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('＋ 写笔记')
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).primaryInk)
        .backgroundColor(colors(this.theme).primary)
        .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
        .borderRadius(RADIUS_PILL)
        .margin({ left: SPACE_SM })
        .onClick(() => this.openCreate())
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  filterPanel() {
    Column() {
      AppTextInput({
        value: this.search,
        placeholder: '搜索标题、正文、栏目或标签',
        onChange: (value: string) => {
          this.search = value;
        }
      })
        .margin({ top: SPACE_LG })

      Segmented({
        options: ['全部', '收藏'],
        selected: this.favOnly ? 1 : 0,
        onSelect: (index: number) => {
          this.favOnly = index === 1;
        }
      })
        .margin({ top: SPACE_MD })

      Scroll() {
        Row() {
          ChoiceChip({
            text: `全部 (${this.notes().length})`,
            active: this.collection === '',
            onTap: () => {
              this.collection = '';
            }
          })
          ForEach(this.collections(), (item: string) => {
            ChoiceChip({
              text: `${item} (${this.collectionCount(item)})`,
              active: this.collection === item,
              onTap: () => {
                this.collection = this.collection === item ? '' : item;
                if (this.collection !== '') {
                  this.tag = '';
                }
              }
            })
          }, (item: string) => `col-${item}`)
        }
        .alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: SPACE_MD })

      if (this.tags().length > 0) {
        Scroll() {
          Row() {
            Text('标签')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
              .margin({ right: SPACE_SM, bottom: SPACE_SM })
            ChoiceChip({
              text: '全部标签',
              active: this.tag === '',
              onTap: () => {
                this.tag = '';
              }
            })
            ForEach(this.tags(), (item: string) => {
              ChoiceChip({
                text: `#${item}`,
                active: this.tag === item,
                onTap: () => {
                  this.tag = this.tag === item ? '' : item;
                  if (this.tag !== '') {
                    this.collection = '';
                  }
                }
              })
            }, (item: string) => `tag-${item}`)
          }
          .alignItems(VerticalAlign.Center)
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ top: SPACE_XS })
      }

      Row() {
        Text(this.hasFilter() ? `筛出 ${this.filtered().length} 篇 / 共 ${this.notes().length} 篇` : `共 ${this.notes().length} 篇笔记`)
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
        Blank()
        if (this.hasFilter()) {
          Text('清除筛选')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).primary)
            .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
            .onClick(() => this.clearFilter())
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: SPACE_SM })

      if (this.notes().length > 0) {
        Segmented({
          options: NOTE_SORT_LABELS,
          selected: this.sortIndex,
          onSelect: (index: number) => {
            this.sortIndex = index;
          }
        })
          .margin({ top: SPACE_SM })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  noteCard(note: Note) {
    Column() {
      Card({ cardPadding: SPACE_LG }) {
        Column() {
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
              if (this.projectName(note.projectId) !== '') {
                Text(this.projectName(note.projectId))
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted)
                  .maxLines(1)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(note.title)
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: SPACE_SM })

            Text(noteExcerpt(note, 120) !== '' ? noteExcerpt(note, 120) : '还没有正文')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: SPACE_SM })

            if (note.tags.length > 0) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(note.tags.slice(0, 6), (item: string) => {
                  Pill({ text: `#${item}`, tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft })
                    .margin({ right: SPACE_XS, top: SPACE_SM })
                }, (item: string) => `${note.id}-${item}`)
                if (note.tags.length > 6) {
                  Text(`+${note.tags.length - 6}`)
                    .fontSize(FONT_XS)
                    .fontColor(colors(this.theme).muted)
                    .margin({ top: SPACE_SM, left: SPACE_XS })
                }
              }
              .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .onClick(() => this.openDetail(note.id))

          LineDivider({ inset: 0 })
            .margin({ top: SPACE_MD, bottom: SPACE_SM })

          Row() {
            Text(`${noteWordCount(note)} 字 · 更新于 ${noteTimeLabel(note.updatedAt)}`)
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(note.pinned ? '取消置顶' : '置顶')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).primary)
              .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
              .onClick(() => this.togglePin(note))
            Text('编辑')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).primary)
              .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
              .onClick(() => this.openEdit(note.id))
            Text('删除')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).accent)
              .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
              .onClick(() => {
                this.removeNote(note);
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
      }
    }
    .width('100%')
    .margin({ bottom: SPACE_MD })
  }

  @Builder
  listSection() {
    Column() {
      if (this.notes().length === 0) {
        EmptyState({
          icon: 'book-open',
          title: '知识库还是空的',
          hint: '把想法、摘录和复盘收进同一个地方，慢慢长成自己的方法。',
          actionText: '写第一篇笔记',
          onAction: () => this.openCreate()
        })
      } else if (this.filtered().length === 0) {
        EmptyState({
          icon: 'search',
          title: '没有匹配的笔记',
          hint: '换个关键词，或者清掉筛选再看看。',
          actionText: '清除筛选',
          onAction: () => this.clearFilter()
        })
      } else {
        ForEach(this.filtered(), (note: Note) => {
          this.noteCard(note)
        }, (note: Note) => `${note.id}-${note.updatedAt}-${note.pinned ? '1' : '0'}`)
      }
    }
    .width('100%')
    .margin({ top: SPACE_LG })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            this.headerRow()
            this.filterPanel()
            this.listSection()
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
