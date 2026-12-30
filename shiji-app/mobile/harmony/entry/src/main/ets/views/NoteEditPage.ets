import { Nav, confirmAction } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_SM, RADIUS_MD, RADIUS_PILL, FONT_XS, FONT_SM, FONT_MD
} from '../common/Theme';
import {
  PageHeader, FormField, AppTextInput, AppTextArea, ChoiceChip, PrimaryButton, GhostButton,
  Icon, LineDivider
} from '../common/Components';
import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { Store } from '../core/Store';
import {
  Note, Attachment, NOTE_COLLECTION_SUGGESTIONS, NOTE_MAX_TITLE, NOTE_MAX_CONTENT,
  NOTE_TAG_MAX, NOTE_ATTACHMENT_MAX
} from '../core/Models';
import { uid } from '../core/DateUtils';
import { normalizeNoteTags } from '../core/Normalize';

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
export struct NoteEditPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop noteId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State title: string = '';
  @State collection: string = '';
  @State customCollection: string = '';
  @State tags: string[] = [];
  @State tagInput: string = '';
  @State content: string = '';
  @State attachments: Attachment[] = [];
  @State pinned: boolean = false;
  @State errorMsg: string = '';
  @State editing: boolean = false;

  aboutToAppear(): void {
    const existing: Note | null = this.existing();
    if (existing !== null) {
      this.editing = true;
      this.title = existing.title;
      this.content = existing.content;
      let matched: boolean = false;
      for (let i = 0; i < NOTE_COLLECTION_SUGGESTIONS.length; i++) {
        if (NOTE_COLLECTION_SUGGESTIONS[i] === existing.collection) {
          matched = true;
          break;
        }
      }
      if (matched) {
        this.collection = existing.collection;
        this.customCollection = '';
      } else {
        this.collection = '';
        this.customCollection = existing.collection;
      }
      const copiedTags: string[] = [];
      for (let i = 0; i < existing.tags.length; i++) {
        copiedTags.push(existing.tags[i]);
      }
      this.tags = copiedTags;
      const copiedAttachments: Attachment[] = [];
      for (let i = 0; i < existing.attachments.length; i++) {
        copiedAttachments.push(existing.attachments[i]);
      }
      this.attachments = copiedAttachments;
      this.pinned = existing.pinned;
      this.tagInput = '';
      this.errorMsg = '';
      return;
    }
    this.editing = false;
    this.title = '';
    this.collection = '';
    this.customCollection = '';
    this.tags = [];
    this.tagInput = '';
    this.content = '';
    this.attachments = [];
    this.pinned = false;
    this.errorMsg = '';
  }

  private existing(): Note | null {
    if (this.noteId === '') {
      return null;
    }
    const list: Note[] = Store.state.notes;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.noteId) {
        return list[i];
      }
    }
    return null;
  }

  private collectionValue(): string {
    if (this.collection !== '') {
      return this.collection;
    }
    return this.customCollection.trim();
  }

  private collectionHint(): string {
    const value: string = this.collectionValue();
    return value === '' ? '未分类' : value;
  }

  private pickSuggestion(value: string): void {
    this.collection = value;
    this.customCollection = '';
    this.errorMsg = '';
  }

  private onCustomCollection(value: string): void {
    this.customCollection = value;
    if (value.trim() !== '') {
      this.collection = '';
    }
    this.errorMsg = '';
  }

  private addTags(): void {
    const raw: string = this.tagInput;
    if (raw.trim() === '') {
      return;
    }
    const parts: string[] = normalizeNoteTags(raw);
    if (parts.length === 0) {
      this.tagInput = '';
      return;
    }
    let added: number = 0;
    let overLimit: boolean = false;
    const next: string[] = [];
    for (let i = 0; i < this.tags.length; i++) {
      next.push(this.tags[i]);
    }
    for (let i = 0; i < parts.length; i++) {
      const tag: string = parts[i];
      let duplicate: boolean = false;
      for (let j = 0; j < next.length; j++) {
        if (next[j].toLowerCase() === tag.toLowerCase()) {
          duplicate = true;
          break;
        }
      }
      if (duplicate) {
        continue;
      }
      if (next.length >= NOTE_TAG_MAX) {
        overLimit = true;
        break;
      }
      next.push(tag);
      added += 1;
    }
    this.tags = next;
    this.tagInput = '';
    this.errorMsg = overLimit ? `最多添加 ${NOTE_TAG_MAX} 个标签，多余的已忽略。` : '';
  }

  private removeTag(tag: string): void {
    const next: string[] = [];
    for (let i = 0; i < this.tags.length; i++) {
      if (this.tags[i] !== tag) {
        next.push(this.tags[i]);
      }
    }
    this.tags = next;
    this.errorMsg = '';
  }

  private removeAttachment(id: string): void {
    const next: Attachment[] = [];
    for (let i = 0; i < this.attachments.length; i++) {
      if (this.attachments[i].id !== id) {
        next.push(this.attachments[i]);
      }
    }
    this.attachments = next;
    this.errorMsg = '';
  }

  private fileNameFromUri(uri: string): string {
    let path: string = uri;
    const query: number = path.indexOf('?');
    if (query >= 0) {
      path = path.substring(0, query);
    }
    const slash: number = path.lastIndexOf('/');
    const raw: string = slash >= 0 ? path.substring(slash + 1) : path;
    let decoded: string = raw;
    try {
      decoded = decodeURIComponent(raw);
    } catch (e) {
      decoded = raw;
    }
    return decoded === '' ? '未命名文件' : decoded;
  }

  private extensionOf(name: string): string {
    const dot: number = name.lastIndexOf('.');
    if (dot < 0 || dot === name.length - 1) {
      return 'file';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  private isImageExt(ext: string): boolean {
    return ext === 'png' || ext === 'jpg' || ext === 'jpeg' || ext === 'gif' || ext === 'webp' ||
      ext === 'bmp' || ext === 'heic';
  }

  private buildAttachment(uri: string): Attachment {
    const name: string = this.fileNameFromUri(uri);
    const ext: string = this.extensionOf(name);
    let size: number = 0;
    try {
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      size = stat.size;
      fileIo.closeSync(file);
    } catch (e) {
      size = 0;
    }
    const item: Attachment = {
      id: uid('att'),
      type: ext,
      name: name,
      size: size,
      kind: this.isImageExt(ext) ? 'image' : 'file',
      createdAt: Date.now()
    };
    return item;
  }

  private async pickAttachments(): Promise<void> {
    if (this.attachments.length >= NOTE_ATTACHMENT_MAX) {
      this.errorMsg = `最多添加 ${NOTE_ATTACHMENT_MAX} 个附件。`;
      return;
    }
    this.errorMsg = '';
    try {
      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = NOTE_ATTACHMENT_MAX - this.attachments.length;
      const uris: string[] = await docPicker.select(options);
      const next: Attachment[] = [];
      for (let i = 0; i < this.attachments.length; i++) {
        next.push(this.attachments[i]);
      }
      for (let i = 0; i < uris.length; i++) {
        if (next.length >= NOTE_ATTACHMENT_MAX) {
          break;
        }
        next.push(this.buildAttachment(uris[i]));
      }
      this.attachments = next;
    } catch (e) {
      const err: Error = e as Error;
      this.errorMsg = `选择文件失败：${err.message !== '' ? err.message : String(e)}`;
    }
  }

  private save(): void {
    const titleValue: string = this.title.trim();
    if (titleValue === '') {
      this.errorMsg = '请填写笔记标题。';
      return;
    }
    if (titleValue.length > NOTE_MAX_TITLE) {
      this.errorMsg = `标题最多 ${NOTE_MAX_TITLE} 个字。`;
      return;
    }
    const collectionValue: string = this.collectionValue();
    if (collectionValue.length > 40) {
      this.errorMsg = '集合名称最多 40 个字。';
      return;
    }
    if (this.content.length > NOTE_MAX_CONTENT) {
      this.errorMsg = `正文最多 ${NOTE_MAX_CONTENT} 个字。`;
      return;
    }
    if (this.tags.length > NOTE_TAG_MAX) {
      this.errorMsg = `最多添加 ${NOTE_TAG_MAX} 个标签。`;
      return;
    }
    if (this.attachments.length > NOTE_ATTACHMENT_MAX) {
      this.errorMsg = `最多添加 ${NOTE_ATTACHMENT_MAX} 个附件。`;
      return;
    }
    const existing: Note | null = this.existing();
    const now: number = Date.now();
    const record: Note = {
      id: existing === null ? uid('n') : existing.id,
      title: titleValue,
      content: this.content,
      collection: collectionValue,
      projectId: existing === null ? '' : existing.projectId,
      tags: this.tags,
      attachments: this.attachments,
      pinned: this.pinned,
      createdAt: existing === null ? now : existing.createdAt,
      updatedAt: now
    };
    Store.upsertNote(record);
    this.errorMsg = '';
    Nav.toast(existing === null ? '笔记已保存' : '笔记已更新');
    Nav.back();
  }

  private async removeNote(): Promise<void> {
    const existing: Note | null = this.existing();
    if (existing === null) {
      return;
    }
    const ok: boolean = await confirmAction('删除笔记？', `「${existing.title}」将被永久删除，操作无法撤销。`, '删除');
    if (!ok) {
      return;
    }
    Store.deleteNote(existing.id);
    Nav.toast('笔记已删除');
    Nav.back();
  }

  @Builder
  titleField() {
    FormField({ label: '标题', hint: `${this.title.length}/${NOTE_MAX_TITLE}` }) {
      AppTextInput({
        value: this.title,
        placeholder: '给这篇笔记起个标题',
        maxLength: NOTE_MAX_TITLE,
        onChange: (value: string) => {
          this.title = value;
          this.errorMsg = '';
        }
      })
    }
  }

  @Builder
  collectionField() {
    FormField({ label: '集合', hint: '可以选一个建议集合，也可以在下面自己填一个（最多 40 个字）。' }) {
      Column() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ChoiceChip({
            text: '未分类',
            active: this.collectionValue() === '',
            onTap: () => {
              this.collection = '';
              this.customCollection = '';
              this.errorMsg = '';
            }
          })
          ForEach(NOTE_COLLECTION_SUGGESTIONS, (item: string) => {
            ChoiceChip({
              text: item,
              active: this.collection === item && this.customCollection.trim() === '',
              onTap: () => this.pickSuggestion(item)
            })
          }, (item: string) => `col-${item}`)
        }
        .width('100%')
        .margin({ bottom: SPACE_SM })

        AppTextInput({
          value: this.customCollection,
          placeholder: '自定义集合，例如：项目复盘',
          maxLength: 40,
          onChange: (value: string) => this.onCustomCollection(value)
        })

        Text(`当前归入：${this.collectionHint()}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: SPACE_XS })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  tagsField() {
    FormField({ label: '标签', hint: `最多 ${NOTE_TAG_MAX} 个标签，每个不超过 24 个字；点标签可移除。` }) {
      Column() {
        Row({ space: SPACE_SM }) {
          Column() {
            AppTextInput({
              value: this.tagInput,
              placeholder: '输入标签，例如：复盘',
              maxLength: 48,
              onChange: (value: string) => {
                this.tagInput = value;
              }
            })
          }
          .layoutWeight(1)

          Text('添加')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).primaryInk)
            .backgroundColor(colors(this.theme).primary)
            .padding({ left: SPACE_MD, right: SPACE_MD, top: 13, bottom: 13 })
            .borderRadius(RADIUS_MD)
            .onClick(() => this.addTags())
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.tags.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.tags, (item: string) => {
              Row() {
                Text(`#${item}`)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).primary)
                Text('×')
                  .fontSize(FONT_SM)
                  .fontColor(colors(this.theme).primary)
                  .margin({ left: SPACE_XS })
              }
              .padding({ left: SPACE_MD, right: SPACE_MD, top: 6, bottom: 6 })
              .backgroundColor(colors(this.theme).primarySoft)
              .borderRadius(RADIUS_PILL)
              .margin({ right: SPACE_SM, top: SPACE_SM })
              .onClick(() => this.removeTag(item))
            }, (item: string) => `tag-${item}`)
          }
          .width('100%')
        } else {
          Text('还没有标签')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .margin({ top: SPACE_SM })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  contentField() {
    FormField({ label: '正文', hint: `支持 Markdown 标题、列表、引用与代码块 · ${this.content.length}/${NOTE_MAX_CONTENT}` }) {
      AppTextArea({
        value: this.content,
        placeholder: '写点什么吧…\n\n# 小标题\n- 要点一\n- 要点二\n\n> 引用一句话',
        minHeight: 220,
        maxLength: NOTE_MAX_CONTENT,
        onChange: (value: string) => {
          this.content = value;
          this.errorMsg = '';
        }
      })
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
          .fontSize(FONT_SM)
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

      Text('移除')
        .fontSize(FONT_SM)
        .fontColor(colors(this.theme).red)
        .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
        .onClick(() => this.removeAttachment(item.id))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
  }

  @Builder
  attachmentField() {
    FormField({ label: '附件', hint: `最多 ${NOTE_ATTACHMENT_MAX} 个；点「添加附件」从文件管理器选择。` }) {
      Column() {
        if (this.attachments.length > 0) {
          Column() {
            ForEach(this.attachments, (item: Attachment, index: number) => {
              Column() {
                this.attachmentRow(item)
                if (index < this.attachments.length - 1) {
                  LineDivider({ inset: 0 })
                }
              }
              .width('100%')
            }, (item: Attachment) => `${item.id}-${item.name}`)
          }
          .width('100%')
          .margin({ bottom: SPACE_SM })
        }

        Row() {
          GhostButton({
            text: this.attachments.length >= NOTE_ATTACHMENT_MAX ? '附件已达上限' : '添加附件',
            onTap: () => {
              this.pickAttachments();
            }
          })
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  pinnedField() {
    FormField({ label: '置顶' }) {
      Row() {
        Column() {
          Text('置顶这篇笔记')
            .fontSize(FONT_MD)
            .fontColor(colors(this.theme).ink)
          Text('置顶后会排在知识库最前面')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.pinned })
          .selectedColor(colors(this.theme).primary)
          .onChange((isOn: boolean) => {
            this.pinned = isOn;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: SPACE_SM, bottom: SPACE_SM })
    }
  }

  build() {
    Column() {
      PageHeader({
        title: this.editing ? '编辑笔记' : '新建笔记',
        subtitle: this.editing ? `归入 ${this.collectionHint()}` : '支持 Markdown 与附件'
      })

      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            this.titleField()
            this.collectionField()
            this.tagsField()
            this.contentField()
            this.attachmentField()
            this.pinnedField()

            if (this.errorMsg !== '') {
              Row() {
                Text(this.errorMsg)
                  .fontSize(FONT_SM)
                  .fontColor(colors(this.theme).red)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(SPACE_MD)
              .backgroundColor(colors(this.theme).bgSoft)
              .borderRadius(RADIUS_SM)
              .margin({ bottom: SPACE_MD })
            }

            Text(this.editing ? '保存后会覆盖原来的笔记内容。' : '保存后可以在知识库里按集合、标签或关键词找到它。')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .width('100%')
              .margin({ top: SPACE_XS })
          }
        }
        .width('100%')
        .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_MD, bottom: SPACE_XXL })
        .alignItems(HorizontalAlign.Start)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .layoutWeight(1)

      Row({ space: SPACE_MD }) {
        if (this.editing) {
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
        }
        Column() {
          PrimaryButton({
            text: this.editing ? '保存修改' : '保存笔记',
            onTap: () => this.save()
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_MD, bottom: SPACE_LG })
      .backgroundColor(colors(this.theme).surface)
      .border({ width: { top: 1 }, color: colors(this.theme).line })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
