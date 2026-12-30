import { Nav, Route, Routes } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_SM, RADIUS_PILL,
  FONT_XS, FONT_SM, FONT_MD, FONT_LG, FONT_XXL, FONT_HERO
} from '../common/Theme';
import {
  Icon, IconButton, SectionTitle, Card, Pill, EmptyState,
  LineDivider, ProgressBar, StatTile, Segmented, ChoiceChip, AppTextInput
} from '../common/Components';
import { Store } from '../core/Store';
import { Transaction, Project, categoryMeta, categoriesFor } from '../core/Models';
import {
  todayStr, monthKey, monthLabel, shiftMonth, formatMoney, roundMoney,
  relativeDayLabel, fullDateLabel
} from '../core/DateUtils';
import {
  monthTransactions, sumTransactions, categoryTotals, budgetSummary,
  CategoryTotal, BudgetSummary
} from '../core/Normalize';

interface DayGroup {
  date: string;
  items: Transaction[];
  expense: number;
  income: number;
}

function groupTransactionsByDay(items: Transaction[]): DayGroup[] {
  const groups: DayGroup[] = [];
  for (let i = 0; i < items.length; i++) {
    const tx: Transaction = items[i];
    let found: number = -1;
    for (let j = 0; j < groups.length; j++) {
      if (groups[j].date === tx.date) {
        found = j;
        break;
      }
    }
    if (found < 0) {
      const created: DayGroup = { date: tx.date, items: [], expense: 0, income: 0 };
      groups.push(created);
      found = groups.length - 1;
    }
    const group: DayGroup = groups[found];
    group.items.push(tx);
    if (tx.type === 'income') {
      group.income = roundMoney(group.income + tx.amount);
    } else {
      group.expense = roundMoney(group.expense + tx.amount);
    }
  }
  groups.sort((a: DayGroup, b: DayGroup) => b.date.localeCompare(a.date));
  for (let i = 0; i < groups.length; i++) {
    const list: Transaction[] = groups[i].items;
    list.sort((a: Transaction, b: Transaction) => b.createdAt - a.createdAt);
  }
  return groups;
}

@Component
export struct LedgerPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State month: string = monthKey(todayStr());
  @State search: string = '';
  @State typeFilter: string = 'all';
  @State categoryFilter: string = '';
  @State projectFilter: string = '';

  private isCurrentMonth(): boolean {
    return this.month === monthKey(todayStr());
  }

  private monthTx(): Transaction[] {
    return monthTransactions(Store.state, this.month);
  }

  private monthIncome(): number {
    return sumTransactions(this.monthTx(), 'income');
  }

  private monthExpense(): number {
    return sumTransactions(this.monthTx(), 'expense');
  }

  private monthBalance(): number {
    return roundMoney(this.monthIncome() - this.monthExpense());
  }

  private budget(): BudgetSummary {
    return budgetSummary(Store.state, this.month);
  }

  private chartType(): string {
    return this.typeFilter === 'income' ? 'income' : 'expense';
  }

  private typeIndex(): number {
    if (this.typeFilter === 'expense') {
      return 1;
    }
    if (this.typeFilter === 'income') {
      return 2;
    }
    return 0;
  }

  private searchMatch(tx: Transaction): boolean {
    const kw: string = this.search.trim().toLowerCase();
    if (kw === '') {
      return true;
    }
    const hay: string = `${tx.category} ${tx.note} ${tx.tags.join(' ')} ${formatMoney(tx.amount)}`.toLowerCase();
    return hay.indexOf(kw) >= 0;
  }

  private projectMatch(tx: Transaction): boolean {
    if (this.projectFilter === '') {
      return true;
    }
    return tx.projectId === this.projectFilter;
  }

  private matches(tx: Transaction): boolean {
    if (this.typeFilter !== 'all' && tx.type !== this.typeFilter) {
      return false;
    }
    if (this.categoryFilter !== '' && tx.category !== this.categoryFilter) {
      return false;
    }
    return this.projectMatch(tx) && this.searchMatch(tx);
  }

  private filteredTx(): Transaction[] {
    const all: Transaction[] = this.monthTx();
    const out: Transaction[] = [];
    for (let i = 0; i < all.length; i++) {
      if (this.matches(all[i])) {
        out.push(all[i]);
      }
    }
    return out;
  }

  // 分类占比用的集合：固定按当前类型（支出/收入），只受项目与搜索影响，点选分类时图形不跳动
  private chartItems(): Transaction[] {
    const all: Transaction[] = this.monthTx();
    const wantType: string = this.chartType();
    const out: Transaction[] = [];
    for (let i = 0; i < all.length; i++) {
      const tx: Transaction = all[i];
      if (tx.type === wantType && this.projectMatch(tx) && this.searchMatch(tx)) {
        out.push(tx);
      }
    }
    return out;
  }

  private chartTotals(): CategoryTotal[] {
    return categoryTotals(this.chartItems(), this.chartType());
  }

  private chartSum(): number {
    return sumTransactions(this.chartItems(), this.chartType());
  }

  private dayGroups(): DayGroup[] {
    return groupTransactionsByDay(this.filteredTx());
  }

  private projects(): Project[] {
    return Store.state.projects;
  }

  private projectName(id: string | null): string {
    if (id === null || id === '') {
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

  private hasFilter(): boolean {
    return this.search.trim() !== '' || this.typeFilter !== 'all' ||
      this.categoryFilter !== '' || this.projectFilter !== '';
  }

  private filterCount(): number {
    return this.filteredTx().length;
  }

  private clearFilter(): void {
    this.search = '';
    this.typeFilter = 'all';
    this.categoryFilter = '';
    this.projectFilter = '';
  }

  private openCreate(): void {
    Nav.push(new Route(Routes.transactionEdit, '', this.projectFilter));
  }

  private openEdit(id: string): void {
    Nav.push(new Route(Routes.transactionEdit, id));
  }

  private openReimbursement(): void {
    Nav.push(new Route(Routes.reimbursement, this.projectFilter));
  }

  @Builder
  headerRow() {
    Row() {
      Column() {
        Text('账本')
          .fontSize(FONT_XXL)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
        Text('钱花在哪里，日子就有迹可循')
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('报销明细')
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).primary)
        .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
        .onClick(() => this.openReimbursement())

      Text('＋ 记一笔')
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).primaryInk)
        .backgroundColor(colors(this.theme).primary)
        .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
        .borderRadius(RADIUS_PILL)
        .margin({ left: SPACE_XS })
        .onClick(() => this.openCreate())
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  monthRow() {
    Row() {
      IconButton({
        name: 'chevron-left',
        iconSize: 20,
        onTap: () => {
          this.month = shiftMonth(this.month, -1);
        }
      })
      Column() {
        Text(monthLabel(this.month))
          .fontSize(FONT_LG)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
        Row() {
          Text(`${this.monthTx().length} 笔`)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted)
          if (!this.isCurrentMonth()) {
            Text(' · 回到本月')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).primary)
              .onClick(() => {
                this.month = monthKey(todayStr());
              })
          }
        }
        .margin({ top: 2 })
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)

      IconButton({
        name: 'chevron-right',
        iconSize: 20,
        onTap: () => {
          this.month = shiftMonth(this.month, 1);
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ top: SPACE_LG })
  }

  @Builder
  summaryCard() {
    Column() {
      Card({ cardPadding: SPACE_LG }) {
        Column() {
          Text('本月支出')
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
          Text(formatMoney(this.monthExpense()))
            .fontSize(FONT_HERO)
            .fontWeight(FontWeight.Bold)
            .fontColor(colors(this.theme).ink)
            .margin({ top: SPACE_XS })

          Row() {
            StatTile({
              label: '本月收入',
              value: formatMoney(this.monthIncome()),
              tint: colors(this.theme).green
            })
            StatTile({
              label: '本月结余',
              value: formatMoney(this.monthBalance()),
              tint: this.monthBalance() >= 0 ? colors(this.theme).ink : colors(this.theme).accent
            })
          }
          .width('100%')
          .margin({ top: SPACE_MD })

          LineDivider({ inset: 0 })
            .margin({ top: SPACE_LG, bottom: SPACE_MD })

          if (this.budget().budget <= 0) {
            Row() {
              Column() {
                Text('还没有设置月度预算')
                  .fontSize(FONT_MD)
                  .fontColor(colors(this.theme).ink)
                Text('到设置里填一个数，花钱更有数。')
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('去设置')
                .fontSize(FONT_SM)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).primary)
                .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
                .onClick(() => Nav.push(new Route(Routes.settings)))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          } else {
            Column() {
              Row() {
                Text(this.budget().spent > this.budget().budget ? '已超出预算' : '预算剩余')
                  .fontSize(FONT_SM)
                  .fontColor(colors(this.theme).muted)
                Blank()
                Text(this.budget().spent > this.budget().budget
                  ? `超支 ${formatMoney(this.budget().spent - this.budget().budget)}`
                  : formatMoney(this.budget().remaining))
                  .fontSize(FONT_MD)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.budget().spent > this.budget().budget ? colors(this.theme).accent : colors(this.theme).ink)
              }
              .width('100%')

              ProgressBar({
                value: this.budget().ratio,
                tint: this.budget().spent > this.budget().budget ? colors(this.theme).accent : colors(this.theme).primary,
                barHeight: 8
              })
                .margin({ top: SPACE_SM })

              Text(`已用 ${formatMoney(this.budget().spent)} / 预算 ${formatMoney(this.budget().budget)}`)
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ top: SPACE_XS })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .margin({ top: SPACE_LG })
  }

  @Builder
  filterPanel() {
    Column() {
      AppTextInput({
        value: this.search,
        placeholder: '搜索分类、备注或金额',
        onChange: (value: string) => {
          this.search = value;
        }
      })
        .margin({ top: SPACE_LG })

      Segmented({
        options: ['全部', '支出', '收入'],
        selected: this.typeIndex(),
        onSelect: (index: number) => {
          if (index === 1) {
            this.typeFilter = 'expense';
          } else if (index === 2) {
            this.typeFilter = 'income';
          } else {
            this.typeFilter = 'all';
          }
        }
      })
        .margin({ top: SPACE_MD })

      if (this.projects().length > 0) {
        Scroll() {
          Row() {
            ChoiceChip({
              text: '全部项目',
              active: this.projectFilter === '',
              onTap: () => {
                this.projectFilter = '';
              }
            })
            ForEach(this.projects(), (item: Project) => {
              ChoiceChip({
                text: item.name,
                active: this.projectFilter === item.id,
                onTap: () => {
                  this.projectFilter = item.id;
                }
              })
            }, (item: Project) => `p-${item.id}`)
          }
          .alignItems(VerticalAlign.Center)
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ top: SPACE_MD })
      }

      Scroll() {
        Row() {
          ChoiceChip({
            text: '全部分类',
            active: this.categoryFilter === '',
            onTap: () => {
              this.categoryFilter = '';
            }
          })
          ForEach(categoriesFor(this.chartType()), (item: string) => {
            ChoiceChip({
              text: item,
              active: this.categoryFilter === item,
              onTap: () => {
                this.categoryFilter = this.categoryFilter === item ? '' : item;
              }
            })
          }, (item: string) => `c-${this.chartType()}-${item}`)
        }
        .alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: SPACE_MD })

      if (this.hasFilter()) {
        Row() {
          Text(`筛选出 ${this.filterCount()} 笔`)
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
          Blank()
          Text('清除筛选')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).primary)
            .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
            .onClick(() => this.clearFilter())
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: SPACE_SM })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  chartSection() {
    Column() {
      SectionTitle({ text: this.chartType() === 'income' ? '收入构成' : '支出构成' })
      if (this.chartTotals().length === 0) {
        Card({ cardPadding: SPACE_LG }) {
          Text(this.chartType() === 'income' ? '本月还没有收入记录。' : '本月还没有支出记录。')
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
        }
      } else {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            ForEach(this.chartTotals(), (item: CategoryTotal) => {
              Column() {
                Row() {
                  Row() {
                    Stack()
                      .width(8)
                      .height(8)
                      .borderRadius(RADIUS_PILL)
                      .backgroundColor(categoryMeta(item.category).color)
                    Text(categoryMeta(item.category).label)
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).ink)
                      .margin({ left: SPACE_SM })
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .width(78)
                  .alignItems(VerticalAlign.Center)

                  ProgressBar({
                    value: item.share,
                    tint: categoryMeta(item.category).color,
                    barHeight: 8
                  })
                    .layoutWeight(1)

                  Text(formatMoney(item.amount))
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).ink)
                    .textAlign(TextAlign.End)
                    .width(82)
                    .maxLines(1)

                  Text(`${Math.round(item.share * 100)}%`)
                    .fontSize(FONT_XS)
                    .fontColor(colors(this.theme).muted)
                    .textAlign(TextAlign.End)
                    .width(40)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .margin({ top: SPACE_SM, bottom: SPACE_SM })
                .onClick(() => {
                  this.categoryFilter = this.categoryFilter === item.category ? '' : item.category;
                })
              }
              .width('100%')
            }, (item: CategoryTotal) => `${this.month}-${item.category}`)

            LineDivider({ inset: 0 })
              .margin({ top: SPACE_XS, bottom: SPACE_SM })

            Row() {
              Text('合计')
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).muted)
              Blank()
              Text(formatMoney(this.chartSum()))
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Bold)
                .fontColor(colors(this.theme).ink)
            }
            .width('100%')
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .margin({ top: SPACE_XL })
  }

  @Builder
  txRow(tx: Transaction) {
    Row() {
      Stack() {
        Icon({
          name: categoryMeta(tx.category).icon,
          iconSize: 18,
          tint: categoryMeta(tx.category).color
        })
      }
      .width(36)
      .height(36)
      .borderRadius(RADIUS_SM)
      .backgroundColor(colors(this.theme).bgSoft)
      .margin({ right: SPACE_MD })

      Column() {
        Row() {
          Text(tx.category)
            .fontSize(FONT_MD)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).ink)
          if (this.projectName(tx.projectId) !== '') {
            Pill({
              text: this.projectName(tx.projectId),
              tint: colors(this.theme).primary,
              bg: colors(this.theme).primarySoft
            })
              .margin({ left: SPACE_SM })
          }
        }
        .alignItems(VerticalAlign.Center)

        if (tx.note !== '') {
          Text(tx.note)
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        if (tx.tags.length > 0) {
          Text(`#${tx.tags.join(' #')}`)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(`${tx.type === 'income' ? '+' : '-'}${formatMoney(tx.amount)}`)
        .fontSize(FONT_MD)
        .fontWeight(FontWeight.Bold)
        .fontColor(tx.type === 'income' ? colors(this.theme).green : colors(this.theme).ink)
        .margin({ left: SPACE_SM })
    }
    .width('100%')
    .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_MD, bottom: SPACE_MD })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.openEdit(tx.id))
  }

  @Builder
  dailyList() {
    Column() {
      SectionTitle({ text: '账目明细' })
      if (this.filteredTx().length === 0) {
        EmptyState({
          icon: 'wallet',
          title: this.hasFilter() ? '没有匹配的账目' : '这个月还没有账目',
          hint: this.hasFilter() ? '换个关键词或清掉筛选再看看。' : '记下第一笔，月底回看就有数了。',
          actionText: this.hasFilter() ? '清除筛选' : '记下第一笔',
          onAction: () => {
            if (this.hasFilter()) {
              this.clearFilter();
            } else {
              this.openCreate();
            }
          }
        })
      } else {
        ForEach(this.dayGroups(), (group: DayGroup) => {
          Column() {
            Row() {
              Text(relativeDayLabel(group.date))
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).ink)
              Text(fullDateLabel(group.date, false))
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
                .margin({ left: SPACE_SM })
              Blank()
              if (group.expense > 0) {
                Text(`支出 ${formatMoney(group.expense)}`)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted)
              }
              if (group.income > 0) {
                Text(`收入 ${formatMoney(group.income)}`)
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).green)
                  .margin({ left: SPACE_SM })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .margin({ bottom: SPACE_SM })

            Card({ cardPadding: 0 }) {
              Column() {
                ForEach(group.items, (tx: Transaction, index: number) => {
                  Column() {
                    this.txRow(tx)
                    if (index < group.items.length - 1) {
                      LineDivider({ inset: 52 })
                    }
                  }
                }, (tx: Transaction) => tx.id)
              }
              .width('100%')
            }
          }
          .width('100%')
          .margin({ bottom: SPACE_LG })
        }, (group: DayGroup) => group.date)
      }
    }
    .width('100%')
    .margin({ top: SPACE_XL })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            this.headerRow()
            this.monthRow()
            this.summaryCard()
            this.filterPanel()
            this.chartSection()
            this.dailyList()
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
