import { Nav, confirmAction } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_SM, FONT_XS, FONT_SM
} from '../common/Theme';
import {
  PageHeader, FormField, AppTextInput, AppTextArea, Segmented, ChoiceChip,
  PrimaryButton, GhostButton, Pill
} from '../common/Components';
import { Store } from '../core/Store';
import { Transaction, Project, categoriesFor, categoryMeta, NOTE_TAG_MAX } from '../core/Models';
import { todayStr, addDays, isValidDate, roundMoney, uid, formatMoney } from '../core/DateUtils';
import { normalizeNoteTags } from '../core/Normalize';

@Component
export struct TransactionEditPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop transactionId: string = '';
  @Prop projectId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State txType: string = 'expense';
  @State amountText: string = '';
  @State category: string = '';
  @State date: string = '';
  @State projectValue: string = '';
  @State tagsText: string = '';
  @State note: string = '';
  @State errorMsg: string = '';
  @State editing: boolean = false;

  aboutToAppear(): void {
    this.date = todayStr();
    const existing: Transaction | null = this.existing();
    if (existing !== null) {
      this.editing = true;
      this.txType = existing.type === 'income' ? 'income' : 'expense';
      this.amountText = existing.amount > 0 ? String(existing.amount) : '';
      this.category = existing.category;
      this.date = isValidDate(existing.date) ? existing.date : todayStr();
      this.projectValue = existing.projectId === null ? '' : existing.projectId;
      this.tagsText = existing.tags.join(' ');
      this.note = existing.note;
      this.errorMsg = '';
      if (!this.categoryValid(this.category)) {
        this.category = this.firstCategory();
      }
      return;
    }
    this.editing = false;
    this.txType = 'expense';
    this.category = this.firstCategory();
    this.date = todayStr();
    this.projectValue = this.projectExists(this.projectId) ? this.projectId : '';
    this.amountText = '';
    this.tagsText = '';
    this.note = '';
    this.errorMsg = '';
  }

  private existing(): Transaction | null {
    if (this.transactionId === '') {
      return null;
    }
    const list: Transaction[] = Store.state.transactions;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.transactionId) {
        return list[i];
      }
    }
    return null;
  }

  private categories(): string[] {
    return categoriesFor(this.txType === 'income' ? 'income' : 'expense');
  }

  private firstCategory(): string {
    const list: string[] = this.categories();
    return list.length > 0 ? list[0] : '其他';
  }

  private categoryValid(value: string): boolean {
    const list: string[] = this.categories();
    for (let i = 0; i < list.length; i++) {
      if (list[i] === value) {
        return true;
      }
    }
    return false;
  }

  private projects(): Project[] {
    return Store.state.projects;
  }

  private projectExists(id: string): boolean {
    if (id === '') {
      return false;
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return true;
      }
    }
    return false;
  }

  private switchType(index: number): void {
    const next: string = index === 1 ? 'income' : 'expense';
    if (next === this.txType) {
      return;
    }
    this.txType = next;
    if (!this.categoryValid(this.category)) {
      this.category = this.firstCategory();
    }
    this.errorMsg = '';
  }

  // 金额输入只保留数字与一个小数点，最多两位小数
  private sanitizeAmount(raw: string): string {
    let out: string = '';
    let hasDot: boolean = false;
    for (let i = 0; i < raw.length; i++) {
      const ch: string = raw.charAt(i);
      if (ch >= '0' && ch <= '9') {
        out += ch;
      } else if ((ch === '.' || ch === '。') && !hasDot) {
        hasDot = true;
        out += '.';
      }
    }
    const dotIndex: number = out.indexOf('.');
    if (dotIndex >= 0 && out.length - dotIndex - 1 > 2) {
      out = out.substring(0, dotIndex + 3);
    }
    return out;
  }

  private parsedAmount(): number {
    const raw: string = this.amountText.trim();
    if (raw === '') {
      return 0;
    }
    const value: number = Number(raw);
    if (!Number.isFinite(value)) {
      return 0;
    }
    return roundMoney(value);
  }

  private amountHint(): string {
    const value: number = this.parsedAmount();
    if (value > 0) {
      return `将记录 ${formatMoney(value)} 元`;
    }
    return '请输入金额，例如 35 或 12.5';
  }

  private tagPreview(): string[] {
    return normalizeNoteTags(this.tagsText);
  }

  private save(): void {
    const rawAmount: string = this.amountText.trim();
    if (rawAmount === '') {
      this.errorMsg = '请输入金额。';
      return;
    }
    const amount: number = Number(rawAmount);
    if (!Number.isFinite(amount)) {
      this.errorMsg = '请输入有效的金额。';
      return;
    }
    const rounded: number = roundMoney(amount);
    if (rounded <= 0) {
      this.errorMsg = '金额需要大于 0。';
      return;
    }
    if (!this.categoryValid(this.category)) {
      this.errorMsg = '请选择分类。';
      return;
    }
    const dateValue: string = this.date.trim();
    if (!isValidDate(dateValue)) {
      this.errorMsg = '请填写正确的日期（YYYY-MM-DD）。';
      return;
    }
    const noteValue: string = this.note.trim();
    if (noteValue.length > 200) {
      this.errorMsg = '备注最多 200 个字。';
      return;
    }
    const existing: Transaction | null = this.existing();
    const record: Transaction = {
      id: existing === null ? uid('tx') : existing.id,
      type: this.txType === 'income' ? 'income' : 'expense',
      amount: rounded,
      category: this.category,
      date: dateValue,
      projectId: this.projectValue === '' ? null : this.projectValue,
      tags: normalizeNoteTags(this.tagsText),
      note: noteValue,
      attachments: existing === null ? [] : existing.attachments,
      createdAt: existing === null ? Date.now() : existing.createdAt
    };
    Store.upsertTransaction(record);
    this.errorMsg = '';
    Nav.toast(existing === null ? '已记一笔' : '账目已更新');
    Nav.back();
  }

  private async removeRecord(): Promise<void> {
    const existing: Transaction | null = this.existing();
    if (existing === null) {
      return;
    }
    const label: string = `${categoryMeta(existing.category).label} ${formatMoney(existing.amount)}`;
    const ok: boolean = await confirmAction('删除账目？', `「${label}」将从账本中移除，操作无法撤销。`, '删除');
    if (!ok) {
      return;
    }
    Store.deleteTransaction(existing.id);
    Nav.toast('账目已删除');
    Nav.back();
  }

  @Builder
  typeField() {
    FormField({ label: '类型' }) {
      Segmented({
        options: ['支出', '收入'],
        selected: this.txType === 'income' ? 1 : 0,
        onSelect: (index: number) => this.switchType(index)
      })
    }
  }

  @Builder
  amountField() {
    FormField({ label: '金额（元）', hint: this.amountHint() }) {
      AppTextInput({
        value: this.amountText,
        placeholder: '0.00',
        inputType: InputType.NUMBER_DECIMAL,
        maxLength: 12,
        onChange: (value: string) => {
          this.amountText = this.sanitizeAmount(value);
          this.errorMsg = '';
        }
      })
    }
  }

  @Builder
  categoryField() {
    FormField({ label: '分类', hint: this.txType === 'income' ? '收入分类' : '支出分类' }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.categories(), (item: string) => {
          ChoiceChip({
            text: item,
            active: this.category === item,
            onTap: () => {
              this.category = item;
              this.errorMsg = '';
            }
          })
        }, (item: string) => `${this.txType}-${item}`)
      }
      .width('100%')
    }
  }

  @Builder
  dateField() {
    FormField({ label: '日期', hint: '格式 YYYY-MM-DD，例如 2026-12-26' }) {
      Column() {
        AppTextInput({
          value: this.date,
          placeholder: todayStr(),
          maxLength: 10,
          onChange: (value: string) => {
            this.date = value;
            this.errorMsg = '';
          }
        })
        Row() {
          ChoiceChip({
            text: '今天',
            active: this.date === todayStr(),
            onTap: () => {
              this.date = todayStr();
              this.errorMsg = '';
            }
          })
          ChoiceChip({
            text: '昨天',
            active: this.date === addDays(todayStr(), -1),
            onTap: () => {
              this.date = addDays(todayStr(), -1);
              this.errorMsg = '';
            }
          })
        }
        .width('100%')
        .margin({ top: SPACE_XS })
      }
      .width('100%')
    }
  }

  @Builder
  projectField() {
    FormField({ label: '关联项目', hint: '关联项目后，可在项目详情里查看报销明细。' }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ChoiceChip({
          text: '不关联',
          active: this.projectValue === '',
          onTap: () => {
            this.projectValue = '';
          }
        })
        ForEach(this.projects(), (item: Project) => {
          ChoiceChip({
            text: item.name,
            active: this.projectValue === item.id,
            onTap: () => {
              this.projectValue = item.id;
            }
          })
        }, (item: Project) => `${item.id}-${item.name}`)
      }
      .width('100%')
    }
  }

  @Builder
  tagsField() {
    FormField({ label: '标签', hint: `空格或逗号分隔，最多 ${NOTE_TAG_MAX} 个；可按标签筛选并导出报销明细。` }) {
      Column() {
        AppTextInput({
          value: this.tagsText,
          placeholder: '例如：差旅 客户',
          maxLength: 120,
          onChange: (value: string) => {
            this.tagsText = value;
          }
        })
        if (this.tagPreview().length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.tagPreview(), (item: string) => {
              Pill({ text: `#${item}`, tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft })
                .margin({ right: SPACE_SM, top: SPACE_SM })
            }, (item: string) => `tag-${item}`)
          }
          .width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  noteField() {
    FormField({ label: '备注', hint: `${this.note.length}/200` }) {
      AppTextArea({
        value: this.note,
        placeholder: '这笔钱花在什么地方了？',
        minHeight: 96,
        maxLength: 200,
        onChange: (value: string) => {
          this.note = value;
          this.errorMsg = '';
        }
      })
    }
  }

  build() {
    Column() {
      PageHeader({
        title: this.editing ? '编辑账目' : '记一笔',
        subtitle: this.editing ? '修改后会同步到账本与报销明细' : '记下这一笔，账本会自动汇总'
      })

      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            this.typeField()
            this.amountField()
            this.categoryField()
            this.dateField()
            this.projectField()
            this.tagsField()
            this.noteField()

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

            Text(this.editing ? '保存后会覆盖原来的记录，删除后无法恢复。' : '保存后可以在账本里按月份、分类或项目筛选。')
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
                this.removeRecord();
              }
            })
          }
          .layoutWeight(1)
        }
        Column() {
          PrimaryButton({
            text: this.editing ? '保存修改' : '保存账目',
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
