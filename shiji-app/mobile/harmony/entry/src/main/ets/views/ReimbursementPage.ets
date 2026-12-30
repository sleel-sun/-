import { Nav, Route, Routes } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_SM, FONT_XS, FONT_SM, FONT_MD, FONT_XL
} from '../common/Theme';
import {
  PageHeader, SectionTitle, Card, PrimaryButton, GhostButton, LineDivider, ChoiceChip
} from '../common/Components';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { Store } from '../core/Store';
import { Project, categoryMeta } from '../core/Models';
import { todayStr, monthKey, monthLabel, shiftMonth, formatMoney } from '../core/DateUtils';
import {
  reimbursementRows, reimbursementSummary, reimbursementCsv, defaultReimbursementRange,
  reimbursementFileName, ReimbursementRow, ReimbursementRange, ReimbursementSummary
} from '../core/Reimbursement';

@Component
export struct ReimbursementPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop projectId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State projectFilter: string = '';
  @State month: string = '';
  @State busy: boolean = false;
  @State errorMsg: string = '';

  aboutToAppear(): void {
    this.month = monthKey(todayStr());
    this.projectFilter = this.projectExists(this.projectId) ? this.projectId : '';
    this.errorMsg = '';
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

  private monthValue(): string {
    return this.month === '' ? monthKey(todayStr()) : this.month;
  }

  private selectedProjectId(): string | null {
    return this.projectFilter === '' ? null : this.projectFilter;
  }

  private projectName(): string {
    if (this.projectFilter === '') {
      return '';
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.projectFilter) {
        return list[i].name;
      }
    }
    return '';
  }

  private rows(): ReimbursementRow[] {
    return reimbursementRows(Store.state, this.selectedProjectId(), this.monthValue());
  }

  private summary(): ReimbursementSummary {
    return reimbursementSummary(this.rows());
  }

  private range(): ReimbursementRange {
    return defaultReimbursementRange(this.monthValue());
  }

  private rangeText(): string {
    const range: ReimbursementRange = this.range();
    return `${range.from} 至 ${range.to}`;
  }

  private csvText(): string {
    return reimbursementCsv(Store.state, this.selectedProjectId(), this.monthValue());
  }

  private shift(step: number): void {
    this.month = shiftMonth(this.monthValue(), step);
    this.errorMsg = '';
  }

  private shortDate(date: string): string {
    return date.length >= 10 ? date.substring(5) : date;
  }

  private tagsText(tags: string[]): string {
    let out: string = '';
    for (let i = 0; i < tags.length; i++) {
      out += `${i === 0 ? '' : ' '}#${tags[i]}`;
    }
    return out;
  }

  private async exportCsv(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.errorMsg = '';
    try {
      const csv: string = this.csvText();
      const range: ReimbursementRange = this.range();
      const fileName: string = reimbursementFileName(range.from, range.to, this.projectName());
      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const path: string = `${context.filesDir}/${fileName}`;
      const file: fileIo.File = fileIo.openSync(
        path,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(file.fd, csv);
      fileIo.closeSync(file);
      Nav.toast(`已导出到：${path}`);
    } catch (e) {
      const err: Error = e as Error;
      this.errorMsg = `导出失败：${err.message !== '' ? err.message : String(e)}`;
      Nav.toast(this.errorMsg);
    }
    this.busy = false;
  }

  private async copyCsv(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.errorMsg = '';
    try {
      const csv: string = this.csvText();
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, csv);
      await pasteboard.getSystemPasteboard().setData(data);
      Nav.toast('CSV 文本已复制，可直接粘贴到聊天或表格里');
    } catch (e) {
      const err: Error = e as Error;
      this.errorMsg = `复制失败：${err.message !== '' ? err.message : String(e)}`;
      Nav.toast(this.errorMsg);
    }
    this.busy = false;
  }

  @Builder
  filterCard() {
    Card({ cardPadding: SPACE_LG }) {
      Column() {
        Row() {
          Text('项目')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).muted)
          Blank()
          Text(this.projectFilter === '' ? '全部项目' : this.projectName())
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).primary)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Flex({ wrap: FlexWrap.Wrap }) {
          ChoiceChip({
            text: '全部项目',
            active: this.projectFilter === '',
            onTap: () => {
              this.projectFilter = '';
            }
          })
          ForEach(Store.state.projects, (item: Project) => {
            ChoiceChip({
              text: item.name,
              active: this.projectFilter === item.id,
              onTap: () => {
                this.projectFilter = item.id;
              }
            })
          }, (item: Project) => `${item.id}-${item.name}`)
        }
        .width('100%')
        .margin({ top: SPACE_SM })

        LineDivider({ inset: 0 })
          .margin({ top: SPACE_SM, bottom: SPACE_MD })

        Row() {
          Text('月份')
            .fontSize(FONT_SM)
            .fontWeight(FontWeight.Medium)
            .fontColor(colors(this.theme).muted)
            .width(44)
          Row() {
            Text('‹')
              .fontSize(FONT_XL)
              .fontColor(colors(this.theme).ink)
              .width(36)
              .height(36)
              .textAlign(TextAlign.Center)
              .onClick(() => this.shift(-1))
            Text(monthLabel(this.monthValue()))
              .fontSize(FONT_MD)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).ink)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
            Text('›')
              .fontSize(FONT_XL)
              .fontColor(colors(this.theme).ink)
              .width(36)
              .height(36)
              .textAlign(TextAlign.Center)
              .onClick(() => this.shift(1))
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(`统计范围：${this.rangeText()}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .width('100%')
          .margin({ top: SPACE_XS })
      }
      .width('100%')
    }
  }

  @Builder
  summaryCard() {
    Card({ cardPadding: SPACE_LG, bg: colors(this.theme).primarySoft }) {
      Column() {
        Text('报销合计')
          .fontSize(FONT_XS)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).primary)
        Text(formatMoney(this.summary().total))
          .fontSize(FONT_XL)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .margin({ top: SPACE_XS })
        Text(`共 ${this.summary().count} 笔支出 · ${this.rangeText()}`)
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .margin({ top: SPACE_XS })
        Row({ space: SPACE_MD }) {
          Column() {
            PrimaryButton({
              text: this.busy ? '处理中…' : '导出 CSV 文件',
              disabled: this.busy,
              onTap: () => {
                this.exportCsv();
              }
            })
          }
          .layoutWeight(1)

          Column() {
            GhostButton({
              text: '复制 CSV 文本',
              onTap: () => {
                this.copyCsv();
              }
            })
          }
          .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: SPACE_MD })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  tableHeader() {
    Row() {
      Text('日期')
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .width(48)
      Text('分类')
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .width(44)
      Text('备注 / 标签')
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .layoutWeight(1)
      Text('金额')
        .fontSize(FONT_XS)
        .fontColor(colors(this.theme).muted2)
        .width(78)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tableRow(row: ReimbursementRow) {
    Column() {
      Row() {
        Text(this.shortDate(row.date))
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .width(48)
        Text(categoryMeta(row.category).label)
          .fontSize(FONT_SM)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width(44)
        Column() {
          if (row.note !== '') {
            Text(row.note)
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).inkSoft)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (row.tags.length > 0) {
            Text(this.tagsText(row.tags))
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).accent)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: row.note !== '' ? 2 : 0 })
          }
          if (row.attachments.length > 0) {
            Text(`附件：${row.attachments.join('、')}`)
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: row.note !== '' || row.tags.length > 0 ? 2 : 0 })
          }
          if (row.note === '' && row.tags.length === 0 && row.attachments.length === 0) {
            Text('—')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted2)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ right: SPACE_SM })

        Text(formatMoney(row.amount))
          .fontSize(FONT_SM)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .width(78)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (this.projectFilter === '' && row.project !== '') {
        Text(`项目：${row.project}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .width('100%')
          .margin({ top: SPACE_XS })
      }
    }
    .width('100%')
    .padding({ top: SPACE_SM, bottom: SPACE_SM })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tableSection() {
    Column() {
      SectionTitle({
        text: `明细表（${this.summary().count} 笔）`,
        action: '去记一笔',
        onAction: () => Nav.push(new Route(Routes.transactionEdit, '', this.projectFilter))
      })

      if (this.rows().length === 0) {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            Text('所选范围内没有符合条件的支出')
              .fontSize(FONT_MD)
              .fontWeight(FontWeight.Medium)
              .fontColor(colors(this.theme).ink)
            Text('换一个项目或月份试试，或者先记一笔带项目和标签的支出。')
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .textAlign(TextAlign.Center)
              .margin({ top: SPACE_XS })
            Row() {
              GhostButton({
                text: '去记一笔',
                onTap: () => Nav.push(new Route(Routes.transactionEdit, '', this.projectFilter))
              })
            }
            .width('100%')
            .margin({ top: SPACE_MD })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            this.tableHeader()
            LineDivider({ inset: 0 })

            ForEach(this.rows(), (row: ReimbursementRow, index: number) => {
              Column() {
                this.tableRow(row)
                if (index < this.rows().length - 1) {
                  LineDivider({ inset: 0 })
                }
              }
              .width('100%')
            }, (row: ReimbursementRow) => `${row.index}-${row.date}-${row.category}-${row.amount}`)

            LineDivider({ inset: 0 })
            Row() {
              Text(`合计（${this.summary().count} 笔）`)
                .fontSize(FONT_SM)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).muted)
                .layoutWeight(1)
              Text(formatMoney(this.summary().total))
                .fontSize(FONT_MD)
                .fontWeight(FontWeight.Bold)
                .fontColor(colors(this.theme).primary)
            }
            .width('100%')
            .padding({ top: SPACE_MD })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      PageHeader({
        title: '报销明细',
        subtitle: this.projectFilter === '' ? '全部项目' : this.projectName()
      })

      Scroll() {
        Column() {
          if (this.storeVersion >= 0) {
            this.filterCard()

            Column() {
              this.summaryCard()
            }
            .width('100%')
            .margin({ top: SPACE_MD })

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
              .margin({ top: SPACE_MD })
            }

            Column() {
              this.tableSection()
            }
            .width('100%')
            .margin({ top: SPACE_XL })

            Text('导出的 CSV 已带 UTF-8 BOM 与 CRLF 换行，可直接用 Excel 打开；文件保存在应用沙箱的 files 目录里。')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .lineHeight(FONT_XS + 8)
              .width('100%')
              .margin({ top: SPACE_LG })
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
