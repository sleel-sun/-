import { Nav, Route, Routes, confirmAction } from '../common/Nav';
import {
  colors, SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL,
  RADIUS_MD, RADIUS_LG,
  FONT_XS, FONT_SM, FONT_MD, FONT_LG
} from '../common/Theme';
import {
  Icon, Card, PrimaryButton, LineDivider, ChoiceChip, AppTextInput
} from '../common/Components';
import { Store } from '../core/Store';
import { uid, nowTimeStr } from '../core/DateUtils';
import { parseMarkdown, inlineText, MdBlock } from '../core/Markdown';
import { AiClient, AiMessage } from '../core/AiClient';

interface ChatMessage {
  id: string;
  role: string;
  content: string;
  time: string;
  error: boolean;
}

const QUICK_PROMPTS: string[] = [
  '总结本周安排',
  '这个月花了多少',
  '项目进度如何',
  '帮我规划今天剩下的时间'
];

@Component
export struct AssistantPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;
  @State messages: ChatMessage[] = [];
  @State input: string = '';
  @State sending: boolean = false;
  private scroller: Scroller = new Scroller();

  private configured(): boolean {
    const ai = Store.state.settings.ai;
    return ai.baseUrl.trim() !== '' && ai.model.trim() !== '';
  }

  private canSend(): boolean {
    return !this.sending && this.input.trim() !== '' && this.configured();
  }

  private appendMessage(msg: ChatMessage): void {
    const next: ChatMessage[] = this.messages.slice();
    next.push(msg);
    this.messages = next;
  }

  private scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 80);
  }

  private errorText(err: Error): string {
    const raw: string = String(err);
    if (raw.indexOf('Error: ') === 0) {
      return raw.substring(7);
    }
    return raw === '' ? '请求失败，请检查接口地址、模型与网络。' : raw;
  }

  private send(text: string): void {
    if (this.sending) {
      return;
    }
    if (!this.configured()) {
      Nav.toast('请先在设置里配置 AI 助手');
      return;
    }
    const content: string = text.trim();
    if (content === '') {
      return;
    }
    this.input = '';
    this.runSend(content);
  }

  private async runSend(content: string): Promise<void> {
    this.appendMessage({
      id: uid('msg'),
      role: 'user',
      content: content,
      time: nowTimeStr(),
      error: false
    });
    this.sending = true;
    this.scrollToBottom();
    try {
      const history: AiMessage[] = [];
      history.push({ role: 'system', content: AiClient.systemPrompt(Store.state) });
      for (let i = 0; i < this.messages.length; i++) {
        const item: ChatMessage = this.messages[i];
        if (!item.error) {
          history.push({ role: item.role, content: item.content });
        }
      }
      const ai = Store.state.settings.ai;
      const reply: string = await AiClient.complete(ai.baseUrl, ai.apiKey, ai.model, history);
      const clean: string = reply.trim() === '' ? '（助手没有返回内容，请再试一次。）' : reply.trim();
      this.appendMessage({
        id: uid('msg'),
        role: 'assistant',
        content: clean,
        time: nowTimeStr(),
        error: false
      });
    } catch (e) {
      this.appendMessage({
        id: uid('msg'),
        role: 'assistant',
        content: `请求失败：${this.errorText(e as Error)}`,
        time: nowTimeStr(),
        error: true
      });
    }
    this.sending = false;
    this.scrollToBottom();
  }

  private async clearChat(): Promise<void> {
    if (this.messages.length === 0) {
      return;
    }
    const ok: boolean = await confirmAction('清除全部对话？', '当前对话记录将被清空，无法恢复。笔记、日程等其他数据不受影响。', '清空');
    if (!ok) {
      return;
    }
    this.messages = [];
    Nav.toast('对话已清除');
  }

  private openSettings(): void {
    Nav.push(new Route(Routes.settings));
  }

  @Builder
  guideCard() {
    Card({ cardPadding: SPACE_LG }) {
      Column() {
        Row() {
          Stack() {
            Icon({ name: 'bot', iconSize: 20, tint: colors(this.theme).primary })
          }
          .width(40)
          .height(40)
          .borderRadius(RADIUS_MD)
          .backgroundColor(colors(this.theme).primarySoft)
          .margin({ right: SPACE_MD })

          Column() {
            Text('还没有连接 AI 助手')
              .fontSize(FONT_LG)
              .fontWeight(FontWeight.Bold)
              .fontColor(colors(this.theme).ink)
            Text('时迹 AI · 本机对话')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted)
              .margin({ top: 2 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('在设置里填写接口地址、模型和可选的 API Key，就能开始对话。接口地址与密钥只保存在这台手机上，不会随同步上传。')
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .lineHeight(21)
          .margin({ top: SPACE_MD })

        PrimaryButton({
          text: '去设置里配置',
          onTap: () => this.openSettings()
        })
          .margin({ top: SPACE_LG })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  welcomeCard() {
    Card({ cardPadding: SPACE_LG }) {
      Column() {
        Text('时迹 AI · 本机对话')
          .fontSize(FONT_XS)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).accent)
        Text('把散落的念头，理成今天的下一步。')
          .fontSize(FONT_LG)
          .fontWeight(FontWeight.Bold)
          .fontColor(colors(this.theme).ink)
          .margin({ top: SPACE_SM })
        Text('我可以帮你安排时间、整理笔记，也能总结这个月的花销、看看项目进度。点下面的快捷问题，或者直接输入。')
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
          .lineHeight(21)
          .margin({ top: SPACE_SM })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  mdBlock(block: MdBlock) {
    if (block.kind === 'heading') {
      Text(inlineText(block.text))
        .fontSize(block.level <= 1 ? FONT_LG : FONT_MD)
        .fontWeight(FontWeight.Bold)
        .fontColor(colors(this.theme).ink)
        .width('100%')
        .margin({ top: SPACE_SM, bottom: SPACE_XS })
    } else if (block.kind === 'list') {
      Column() {
        ForEach(block.items, (item: string, index: number) => {
          Row() {
            Text(block.ordered ? `${index + 1}.` : '•')
              .fontSize(FONT_MD)
              .fontColor(colors(this.theme).primary)
              .width(22)
            Text(inlineText(item))
              .fontSize(FONT_MD)
              .fontColor(colors(this.theme).inkSoft)
              .lineHeight(22)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ bottom: SPACE_XS })
        }, (item: string, index: number) => `${index}-${item}`)
      }
      .width('100%')
      .margin({ top: SPACE_XS, bottom: SPACE_XS })
    } else if (block.kind === 'quote') {
      Column() {
        ForEach(block.items, (item: string, index: number) => {
          Text(inlineText(item))
            .fontSize(FONT_MD)
            .fontColor(colors(this.theme).muted)
            .fontStyle(FontStyle.Italic)
            .lineHeight(22)
            .width('100%')
        }, (item: string, index: number) => `${index}-${item}`)
      }
      .width('100%')
      .padding({ left: SPACE_MD, top: SPACE_XS, bottom: SPACE_XS })
      .border({ width: { left: 3 }, color: colors(this.theme).primary })
      .margin({ top: SPACE_SM, bottom: SPACE_SM })
    } else if (block.kind === 'code') {
      Text(block.text)
        .fontSize(FONT_SM)
        .fontColor(colors(this.theme).inkSoft)
        .fontFamily('monospace')
        .lineHeight(20)
        .width('100%')
        .padding(SPACE_MD)
        .backgroundColor(colors(this.theme).bgSoft)
        .borderRadius(RADIUS_MD)
        .margin({ top: SPACE_SM, bottom: SPACE_SM })
    } else if (block.kind === 'hr') {
      LineDivider({ inset: 0 })
        .margin({ top: SPACE_MD, bottom: SPACE_MD })
    } else {
      Text(inlineText(block.text))
        .fontSize(FONT_MD)
        .fontColor(colors(this.theme).inkSoft)
        .lineHeight(23)
        .width('100%')
        .margin({ top: SPACE_XS, bottom: SPACE_XS })
    }
  }

  @Builder
  messageBubble(msg: ChatMessage) {
    if (msg.role === 'user') {
      Column() {
        Row() {
          Blank()
          Text(msg.content)
            .fontSize(FONT_MD)
            .fontColor(colors(this.theme).primaryInk)
            .lineHeight(22)
            .backgroundColor(colors(this.theme).primary)
            .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
            .borderRadius(RADIUS_LG)
            .constraintSize({ maxWidth: '82%' })
        }
        .width('100%')

        Text(`你 · ${msg.time}`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .margin({ top: SPACE_XS })
      }
      .width('100%')
      .alignItems(HorizontalAlign.End)
      .margin({ bottom: SPACE_LG })
    } else {
      Row() {
        Stack() {
          Icon({
            name: msg.error ? 'alert-triangle' : 'bot',
            iconSize: 16,
            tint: msg.error ? colors(this.theme).accent : colors(this.theme).primary
          })
        }
        .width(28)
        .height(28)
        .borderRadius(RADIUS_MD)
        .backgroundColor(msg.error ? colors(this.theme).accentSoft : colors(this.theme).primarySoft)
        .margin({ right: SPACE_SM })

        Column() {
          Text(`${msg.error ? '时迹助手 · 请求失败' : '时迹助手'} · ${msg.time}`)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)

          Column() {
            if (msg.error) {
              Text(msg.content)
                .fontSize(FONT_MD)
                .fontColor(colors(this.theme).accent)
                .lineHeight(23)
                .width('100%')
            } else {
              ForEach(parseMarkdown(msg.content), (block: MdBlock, index: number) => {
                this.mdBlock(block)
              }, (block: MdBlock, index: number) => `${index}-${block.kind}-${block.text.length}-${block.items.length}`)
            }
          }
          .width('100%')
          .padding(SPACE_MD)
          .backgroundColor(msg.error ? colors(this.theme).accentSoft : colors(this.theme).surface)
          .borderRadius(RADIUS_LG)
          .border({ width: 1, color: msg.error ? colors(this.theme).accentSoft : colors(this.theme).line })
          .margin({ top: SPACE_XS })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ bottom: SPACE_LG })
    }
  }

  @Builder
  typingBubble() {
    Row() {
      Stack() {
        Icon({ name: 'bot', iconSize: 16, tint: colors(this.theme).primary })
      }
      .width(28)
      .height(28)
      .borderRadius(RADIUS_MD)
      .backgroundColor(colors(this.theme).primarySoft)
      .margin({ right: SPACE_SM })

      Row() {
        Text('思考中…')
          .fontSize(FONT_SM)
          .fontColor(colors(this.theme).muted)
      }
      .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
      .backgroundColor(colors(this.theme).surface)
      .borderRadius(RADIUS_LG)
      .border({ width: 1, color: colors(this.theme).line })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ bottom: SPACE_LG })
  }

  @Builder
  chatBody() {
    Scroll(this.scroller) {
      Column() {
        if (this.messages.length === 0) {
          this.welcomeCard()
        } else {
          ForEach(this.messages, (msg: ChatMessage) => {
            this.messageBubble(msg)
          }, (msg: ChatMessage) => msg.id)
        }
        if (this.sending) {
          this.typingBubble()
        }
      }
      .width('100%')
      .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_SM, bottom: SPACE_LG })
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  quickPrompts() {
    Scroll() {
      Row() {
        ForEach(QUICK_PROMPTS, (item: string) => {
          ChoiceChip({
            text: item,
            active: false,
            onTap: () => {
              this.send(item);
            }
          })
        }, (item: string) => item)
      }
      .alignItems(VerticalAlign.Center)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .padding({ left: SPACE_XL, right: SPACE_XL })
    .margin({ bottom: SPACE_XS })
  }

  @Builder
  inputBar() {
    Row() {
      Column() {
        AppTextInput({
          value: this.input,
          placeholder: this.sending ? '助手正在思考…' : '问点什么，比如「这个月花了多少」',
          maxLength: 1000,
          onChange: (value: string) => {
            this.input = value;
          }
        })
      }
      .layoutWeight(1)

      Text(this.sending ? '…' : '发送')
        .fontSize(FONT_MD)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.canSend() ? colors(this.theme).primaryInk : colors(this.theme).muted2)
        .textAlign(TextAlign.Center)
        .width(68)
        .height(46)
        .backgroundColor(this.canSend() ? colors(this.theme).primary : colors(this.theme).bgSoft)
        .borderRadius(RADIUS_MD)
        .margin({ left: SPACE_SM })
        .onClick(() => {
          if (this.canSend()) {
            this.send(this.input);
          }
        })
    }
    .width('100%')
    .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_SM, bottom: SPACE_LG })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      if (this.storeVersion >= 0) {
        if (!this.configured()) {
          Scroll() {
            Column() {
              this.guideCard()
              Column() {
                Card({ cardPadding: SPACE_LG }) {
                  Column() {
                    Text('连接后可以做什么')
                      .fontSize(FONT_MD)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(colors(this.theme).ink)
                    Text('· 总结本周安排，帮你规划今天剩下的时间')
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).muted)
                      .margin({ top: SPACE_SM })
                    Text('· 看看这个月花了多少、哪类花得最多')
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).muted)
                      .margin({ top: SPACE_XS })
                    Text('· 梳理项目进度，整理笔记要点')
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).muted)
                      .margin({ top: SPACE_XS })
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                }
              }
              .width('100%')
              .margin({ top: SPACE_LG })
            }
            .width('100%')
            .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_SM, bottom: SPACE_XXL })
            .alignItems(HorizontalAlign.Start)
          }
          .scrollBar(BarState.Off)
          .width('100%')
          .layoutWeight(1)
        } else {
          Row() {
            Text('对话仅保留在当前页面，退出后清空。')
              .fontSize(FONT_XS)
              .fontColor(colors(this.theme).muted2)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.messages.length > 0) {
              Text('清空对话')
                .fontSize(FONT_XS)
                .fontWeight(FontWeight.Medium)
                .fontColor(colors(this.theme).primary)
                .padding({ left: SPACE_SM, top: SPACE_XS, bottom: SPACE_XS })
                .onClick(() => {
                  this.clearChat();
                })
            }
          }
          .width('100%')
          .padding({ left: SPACE_XL, right: SPACE_XL, top: SPACE_XS, bottom: SPACE_XS })
          .alignItems(VerticalAlign.Center)

          this.chatBody()

          if (!this.sending) {
            this.quickPrompts()
          }
          this.inputBar()
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
