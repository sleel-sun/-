import { ICON_FILL, ICON_STROKE } from './Icons';
import { BRAND_GREEN, BRAND_PAPER, BRAND_RED, colors, Palette, RADIUS_LG, RADIUS_MD, RADIUS_PILL, RADIUS_SM, SPACE_LG, SPACE_MD, SPACE_SM, SPACE_XL, SPACE_XS, FONT_MD, FONT_SM, FONT_XS, FONT_LG, FONT_XL } from './Theme';
import { Nav } from './Nav';

// 图标：24x24 视图盒，描边 1.7，支持填充型图标
@Component
export struct Icon {
  @StorageLink('theme') theme: string = 'light';
  @Prop name: string = 'info';
  @Prop iconSize: number = 22;
  @Prop tint: string = '';
  @Prop weight: number = 1.7;

  build() {
    Shape() {
      Path()
        .commands(ICON_STROKE[this.name] ?? '')
        .fill(Color.Transparent)
        .stroke(this.tint !== '' ? this.tint : colors(this.theme).inkSoft)
        .strokeWidth(this.weight)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
      if ((ICON_FILL[this.name] ?? '') !== '') {
        Path()
          .commands(ICON_FILL[this.name])
          .fill(this.tint !== '' ? this.tint : colors(this.theme).inkSoft)
      }
    }
    .viewPort({ x: 0, y: 0, width: 24, height: 24 })
    .width(this.iconSize)
    .height(this.iconSize)
  }
}

// 品牌标识：墨绿方印 + 米白「时」字 + 朱红落点。两套主题下均为常量，深色不反色。
@Component
export struct BrandMark {
  @Prop markSize: number = 36;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text('时')
        .fontSize(this.markSize * 0.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(BRAND_PAPER)
      Circle()
        .width(this.markSize * 0.17)
        .height(this.markSize * 0.17)
        .fill(BRAND_RED)
        .position({ x: this.markSize * 0.64, y: this.markSize * 0.64 })
    }
    .width(this.markSize)
    .height(this.markSize)
    .borderRadius(this.markSize * 0.33)
    .backgroundColor(BRAND_GREEN)
    .clip(true)
  }
}

// 圆角图标按钮（44x44 触控区）
@Component
export struct IconButton {
  @StorageLink('theme') theme: string = 'light';
  @Prop name: string = 'chevron-left';
  @Prop tint: string = '';
  @Prop iconSize: number = 22;
  @Prop bg: string = '';
  onTap: () => void = () => {};

  build() {
    Stack() {
      Icon({ name: this.name, iconSize: this.iconSize, tint: this.tint !== '' ? this.tint : colors(this.theme).ink })
    }
    .width(44)
    .height(44)
    .borderRadius(RADIUS_PILL)
    .backgroundColor(this.bg !== '' ? this.bg : Color.Transparent)
    .stateStyles({
      pressed: { .opacity(0.6) },
      normal: { .opacity(1) }
    })
    .onClick(() => this.onTap())
  }
}

// 二级页面顶栏：返回 + 标题 + 右侧操作
@Component
export struct PageHeader {
  @StorageLink('theme') theme: string = 'light';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop rightText: string = '';
  @Prop rightIcon: string = '';
  @Prop showBack: boolean = true;
  onRight: () => void = () => {};

  build() {
    Row() {
      if (this.showBack) {
        IconButton({ name: 'chevron-left', iconSize: 24, onTap: () => Nav.back() })
      }
      Column() {
        Text(this.title)
          .fontSize(FONT_XL)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle !== '') {
          Text(this.subtitle)
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: this.showBack ? SPACE_XS : SPACE_SM })

      if (this.rightText !== '') {
        Text(this.rightText)
          .fontSize(FONT_MD)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).primary)
          .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
          .onClick(() => this.onRight())
      }
      if (this.rightIcon !== '') {
        IconButton({ name: this.rightIcon, iconSize: 22, onTap: () => this.onRight() })
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: SPACE_SM, right: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }
}

// 区块标题 + 可选右侧操作
@Component
export struct SectionTitle {
  @StorageLink('theme') theme: string = 'light';
  @Prop text: string = '';
  @Prop action: string = '';
  onAction: () => void = () => {};

  build() {
    Row() {
      Text(this.text)
        .fontSize(FONT_LG)
        .fontWeight(FontWeight.Bold)
        .fontColor(colors(this.theme).ink)
        .layoutWeight(1)
      if (this.action !== '') {
        Text(this.action)
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).primary)
          .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ bottom: SPACE_SM })
  }
}

// 卡片容器（圆角 + 细描边 + 表面色）
@Component
export struct Card {
  @StorageLink('theme') theme: string = 'light';
  @Prop cardPadding: number = SPACE_LG;
  @Prop radius: number = RADIUS_LG;
  @Prop bg: string = '';
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.cardPadding)
    .backgroundColor(this.bg !== '' ? this.bg : colors(this.theme).surface)
    .borderRadius(this.radius)
    .border({ width: 1, color: colors(this.theme).line })
  }
}

// 胶囊标签
@Component
export struct Pill {
  @StorageLink('theme') theme: string = 'light';
  @Prop text: string = '';
  @Prop tint: string = '';
  @Prop bg: string = '';
  @Prop small: boolean = true;

  build() {
    Text(this.text)
      .fontSize(this.small ? FONT_XS : FONT_SM)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.tint !== '' ? this.tint : colors(this.theme).muted)
      .backgroundColor(this.bg !== '' ? this.bg : colors(this.theme).bgSoft)
      .padding({ left: SPACE_SM, right: SPACE_SM, top: 3, bottom: 3 })
      .borderRadius(RADIUS_PILL)
      .maxLines(1)
  }
}

// 空状态
@Component
export struct EmptyState {
  @StorageLink('theme') theme: string = 'light';
  @Prop icon: string = 'inbox';
  @Prop title: string = '';
  @Prop hint: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};

  build() {
    Column() {
      Stack() {
        Icon({ name: this.icon, iconSize: 30, tint: colors(this.theme).muted2 })
      }
      .width(64)
      .height(64)
      .borderRadius(32)
      .backgroundColor(colors(this.theme).bgSoft)

      Text(this.title)
        .fontSize(FONT_LG)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).ink)
        .margin({ top: SPACE_MD })
      if (this.hint !== '') {
        Text(this.hint)
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .textAlign(TextAlign.Center)
          .margin({ top: SPACE_XS })
      }
      if (this.actionText !== '') {
        Text(this.actionText)
          .fontSize(FONT_MD)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).primaryInk)
          .backgroundColor(colors(this.theme).primary)
          .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_SM, bottom: SPACE_SM })
          .borderRadius(RADIUS_PILL)
          .margin({ top: SPACE_LG })
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .padding({ top: 48, bottom: 48, left: SPACE_XL, right: SPACE_XL })
    .alignItems(HorizontalAlign.Center)
  }
}

// 主按钮
@Component
export struct PrimaryButton {
  @StorageLink('theme') theme: string = 'light';
  @Prop text: string = '';
  @Prop disabled: boolean = false;
  @Prop tint: string = '';
  onTap: () => void = () => {};

  build() {
    Text(this.text)
      .fontSize(FONT_MD)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.tint !== '' ? this.tint : colors(this.theme).primaryInk)
      .textAlign(TextAlign.Center)
      .width('100%')
      .height(48)
      .backgroundColor(this.disabled ? colors(this.theme).muted2 : colors(this.theme).primary)
      .borderRadius(RADIUS_MD)
      .opacity(this.disabled ? 0.5 : 1)
      .onClick(() => {
        if (!this.disabled) {
          this.onTap();
        }
      })
  }
}

// 次级按钮
@Component
export struct GhostButton {
  @StorageLink('theme') theme: string = 'light';
  @Prop text: string = '';
  @Prop danger: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.text)
      .fontSize(FONT_MD)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.danger ? colors(this.theme).accent : colors(this.theme).ink)
      .textAlign(TextAlign.Center)
      .width('100%')
      .height(48)
      .backgroundColor(colors(this.theme).bgSoft)
      .borderRadius(RADIUS_MD)
      .onClick(() => this.onTap())
  }
}

// 列表行：图标 + 标题/副标题 + 右侧文本/箭头
@Component
export struct ListRow {
  @StorageLink('theme') theme: string = 'light';
  @Prop icon: string = '';
  @Prop iconTint: string = '';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop rightText: string = '';
  @Prop rightTint: string = '';
  @Prop showChevron: boolean = true;
  @Prop showDivider: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column() {
      Row() {
        if (this.icon !== '') {
          Stack() {
            Icon({ name: this.icon, iconSize: 20, tint: this.iconTint !== '' ? this.iconTint : colors(this.theme).inkSoft })
          }
          .width(36)
          .height(36)
          .borderRadius(10)
          .backgroundColor(colors(this.theme).bgSoft)
          .margin({ right: SPACE_MD })
        }
        Column() {
          Text(this.title)
            .fontSize(FONT_MD)
            .fontColor(colors(this.theme).ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.subtitle !== '') {
            Text(this.subtitle)
              .fontSize(FONT_SM)
              .fontColor(colors(this.theme).muted)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.rightText !== '') {
          Text(this.rightText)
            .fontSize(FONT_SM)
            .fontColor(this.rightTint !== '' ? this.rightTint : colors(this.theme).muted)
            .margin({ left: SPACE_SM })
        }
        if (this.showChevron) {
          Icon({ name: 'chevron-right', iconSize: 16, tint: colors(this.theme).muted2 })
            .margin({ left: SPACE_XS })
        }
      }
      .width('100%')
      .height(this.subtitle !== '' ? 64 : 52)
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.onTap())

      if (this.showDivider) {
        Divider().color(colors(this.theme).line).margin({ left: this.icon !== '' ? 48 : 0 })
      }
    }
    .width('100%')
  }
}

// 分隔线
@Component
export struct LineDivider {
  @StorageLink('theme') theme: string = 'light';
  @Prop inset: number = 0;

  build() {
    Divider()
      .color(colors(this.theme).line)
      .strokeWidth(1)
      .margin({ left: this.inset, right: this.inset })
  }
}

// 进度条
@Component
export struct ProgressBar {
  @StorageLink('theme') theme: string = 'light';
  @Prop value: number = 0;
  @Prop tint: string = '';
  @Prop barHeight: number = 6;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(this.barHeight)
        .borderRadius(this.barHeight / 2)
        .backgroundColor(colors(this.theme).bgSoft)
      Row()
        .width(`${Math.max(0, Math.min(1, this.value)) * 100}%`)
        .height(this.barHeight)
        .borderRadius(this.barHeight / 2)
        .backgroundColor(this.tint !== '' ? this.tint : colors(this.theme).primary)
    }
    .width('100%')
    .height(this.barHeight)
  }
}

// 统计块：标签 + 数值 + 提示
@Component
export struct StatTile {
  @StorageLink('theme') theme: string = 'light';
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop hint: string = '';
  @Prop tint: string = '';

  build() {
    Column() {
      Text(this.label)
        .fontSize(FONT_SM)
        .fontColor(colors(this.theme).muted)
      Text(this.value)
        .fontSize(FONT_XL)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tint !== '' ? this.tint : colors(this.theme).ink)
        .margin({ top: SPACE_XS })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.hint !== '') {
        Text(this.hint)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: 2 })
          .maxLines(1)
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding(SPACE_MD)
    .backgroundColor(colors(this.theme).bgSoft)
    .borderRadius(RADIUS_MD)
  }
}

// 分段选择器
@Component
export struct Segmented {
  @StorageLink('theme') theme: string = 'light';
  @Prop options: string[] = [];
  @Prop selected: number = 0;
  onSelect: (index: number) => void = () => {};

  build() {
    Row() {
      ForEach(this.options, (item: string, index: number) => {
        Text(item)
          .fontSize(FONT_SM)
          .fontWeight(index === this.selected ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(index === this.selected ? colors(this.theme).primaryInk : colors(this.theme).muted)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(36)
          .backgroundColor(index === this.selected ? colors(this.theme).primary : Color.Transparent)
          .borderRadius(RADIUS_PILL)
          .onClick(() => this.onSelect(index))
      }, (item: string, index: number) => `${index}-${item}`)
    }
    .width('100%')
    .padding(3)
    .backgroundColor(colors(this.theme).bgSoft)
    .borderRadius(RADIUS_PILL)
  }
}

// 可选中标签（用于分类 / 状态 / 标签选择）
@Component
export struct ChoiceChip {
  @StorageLink('theme') theme: string = 'light';
  @Prop text: string = '';
  @Prop active: boolean = false;
  @Prop activeColor: string = '';
  onTap: () => void = () => {};

  build() {
    Text(this.text)
      .fontSize(FONT_SM)
      .fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.active ? colors(this.theme).primaryInk : colors(this.theme).inkSoft)
      .backgroundColor(this.active ? (this.activeColor !== '' ? this.activeColor : colors(this.theme).primary) : colors(this.theme).bgSoft)
      .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
      .borderRadius(RADIUS_PILL)
      .margin({ right: SPACE_SM, bottom: SPACE_SM })
      .onClick(() => this.onTap())
  }
}

// 表单字段：标签 + 内容
@Component
export struct FormField {
  @StorageLink('theme') theme: string = 'light';
  @Prop label: string = '';
  @Prop hint: string = '';
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
  }

  build() {
    Column() {
      Text(this.label)
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).muted)
        .margin({ bottom: SPACE_SM })
      this.content()
      if (this.hint !== '') {
        Text(this.hint)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: SPACE_XS })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: SPACE_LG })
  }
}

// 单行输入框（统一样式）
@Component
export struct AppTextInput {
  @StorageLink('theme') theme: string = 'light';
  @Prop value: string = '';
  @Prop placeholder: string = '';
  @Prop inputType: InputType = InputType.Normal;
  @Prop maxLength: number = 200;
  onChange: (value: string) => void = () => {};

  build() {
    TextInput({ text: this.value, placeholder: this.placeholder })
      .fontSize(FONT_MD)
      .fontColor(colors(this.theme).ink)
      .placeholderColor(colors(this.theme).muted2)
      .backgroundColor(colors(this.theme).bgSoft)
      .borderRadius(RADIUS_MD)
      .height(46)
      .maxLength(this.maxLength)
      .type(this.inputType)
      .width('100%')
      .onChange((val: string) => this.onChange(val))
  }
}

// 多行输入框
@Component
export struct AppTextArea {
  @StorageLink('theme') theme: string = 'light';
  @Prop value: string = '';
  @Prop placeholder: string = '';
  @Prop minHeight: number = 120;
  @Prop maxLength: number = 20000;
  onChange: (value: string) => void = () => {};

  build() {
    TextArea({ text: this.value, placeholder: this.placeholder })
      .fontSize(FONT_MD)
      .fontColor(colors(this.theme).ink)
      .placeholderColor(colors(this.theme).muted2)
      .backgroundColor(colors(this.theme).bgSoft)
      .borderRadius(RADIUS_MD)
      .padding(SPACE_MD)
      .constraintSize({ minHeight: this.minHeight })
      .maxLength(this.maxLength)
      .width('100%')
      .onChange((val: string) => this.onChange(val))
  }
}
