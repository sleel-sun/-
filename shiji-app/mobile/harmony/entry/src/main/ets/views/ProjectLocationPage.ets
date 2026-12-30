import { common, Want } from '@kit.AbilityKit';
import { confirmAction, Nav } from '../common/Nav';
import {
  AppTextInput,
  Card,
  FormField,
  GhostButton,
  Icon,
  PageHeader,
  PrimaryButton,
  SectionTitle,
} from '../common/Components';
import {
  colors,
  FONT_LG,
  FONT_MD,
  FONT_SM,
  FONT_XS,
  RADIUS_MD,
  RADIUS_PILL,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XL,
  SPACE_XS,
  SPACE_XXL,
} from '../common/Theme';
import { Store } from '../core/Store';
import { Project, ProjectLocation, PROJECT_LOCATION_MAX_ADDRESS } from '../core/Models';
import {
  capturedTimeText,
  formatProjectCoords,
  GeoPoint,
  NavLink,
  ProjectGeo,
} from '../core/ProjectGeo';
import { Weather } from '../core/Weather';

// 项目位置：定位、逆地理地址、保存/清除、导航链接
@Component
export struct ProjectLocationPage {
  @StorageLink('theme') theme: string = 'light';
  @Prop projectId: string = '';
  @StorageLink('storeVersion') storeVersion: number = 0;

  @State locating: boolean = false;
  @State hasPending: boolean = false;
  @State pendingLat: number = 0;
  @State pendingLng: number = 0;
  @State pendingAddress: string = '';
  @State pendingCapturedAt: number = 0;
  @State message: string = '';
  @State messageError: boolean = false;

  private findProject(): Project | null {
    if (this.projectId === '') {
      return null;
    }
    const list: Project[] = Store.state.projects;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.projectId) {
        return list[i];
      }
    }
    return null;
  }

  private projectName(): string {
    const project: Project | null = this.findProject();
    return project !== null ? project.name : '项目';
  }

  private saved(): ProjectLocation | null {
    if (this.storeVersion < 0) {
      return null;
    }
    const project: Project | null = this.findProject();
    return project !== null ? project.location : null;
  }

  private savedCoords(): string {
    const loc: ProjectLocation | null = this.saved();
    if (loc === null) {
      return '';
    }
    return formatProjectCoords(loc);
  }

  private savedTime(): string {
    const loc: ProjectLocation | null = this.saved();
    if (loc === null) {
      return '';
    }
    return capturedTimeText(loc);
  }

  private navLinks(): NavLink[] {
    const loc: ProjectLocation | null = this.saved();
    if (loc === null) {
      return [];
    }
    return ProjectGeo.navigationLinks(loc);
  }

  private pendingCoords(): string {
    if (!this.hasPending) {
      return '';
    }
    return `${this.pendingLat.toFixed(6)}, ${this.pendingLng.toFixed(6)}`;
  }

  private pendingTime(): string {
    if (!this.hasPending || this.pendingCapturedAt <= 0) {
      return '';
    }
    const d: Date = new Date(this.pendingCapturedAt);
    const mm: string = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    const hh: string = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    return `${d.getMonth() + 1}-${d.getDate()} ${hh}:${mm}`;
  }

  private setMessage(text: string, error: boolean): void {
    this.message = text;
    this.messageError = error;
  }

  private async locateNow(): Promise<void> {
    if (this.locating) {
      return;
    }
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      this.setMessage('应用尚未就绪，请稍后再试。', true);
      return;
    }
    this.locating = true;
    this.setMessage('正在获取当前位置…', false);
    try {
      const granted: boolean = await ProjectGeo.requestPermission(ctx);
      if (!granted) {
        this.setMessage('定位权限未开启，请在系统设置里允许时迹使用位置。', true);
        this.locating = false;
        return;
      }
      const point: GeoPoint = await ProjectGeo.locate(ctx);
      this.pendingLat = point.latitude;
      this.pendingLng = point.longitude;
      this.pendingCapturedAt = Date.now();
      this.hasPending = true;
      this.pendingAddress = '';
      this.setMessage('已获取坐标，正在解析地址…', false);
      const address: string = await Weather.reverseGeocode(ctx, point.latitude, point.longitude);
      if (address !== '') {
        this.pendingAddress = address;
        this.setMessage('地址解析完成，确认无误后点「保存位置」。', false);
      } else {
        this.setMessage('未能解析出地址，可以手动填写，或直接保存坐标。', false);
      }
    } catch (e) {
      this.setMessage(String(e), true);
    }
    this.locating = false;
  }

  private savePending(): void {
    if (!this.hasPending) {
      Nav.toast('请先获取当前位置');
      return;
    }
    if (this.findProject() === null) {
      Nav.toast('所属项目不存在，无法保存位置');
      return;
    }
    const address: string = this.pendingAddress.trim().slice(0, PROJECT_LOCATION_MAX_ADDRESS);
    const location: ProjectLocation = {
      latitude: this.pendingLat,
      longitude: this.pendingLng,
      address: address,
      capturedAt: this.pendingCapturedAt > 0 ? this.pendingCapturedAt : Date.now(),
    };
    Store.setProjectLocation(this.projectId, location);
    this.hasPending = false;
    this.pendingAddress = '';
    this.setMessage('位置已保存，可直接使用下方导航链接出发。', false);
    Nav.toast('项目位置已保存');
  }

  private discardPending(): void {
    this.hasPending = false;
    this.pendingAddress = '';
    this.setMessage('', false);
  }

  private clearSaved(): void {
    if (this.saved() === null) {
      return;
    }
    confirmAction('清除位置', '清除后将无法从项目里直接导航到此处，确定清除吗？', '清除')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.setProjectLocation(this.projectId, null);
        Nav.toast('项目位置已清除');
      });
  }

  private openNav(name: string, url: string): void {
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      Nav.toast(`请手动打开：${url}`);
      return;
    }
    const want: Want = { action: 'ohos.want.action.viewData', uri: url };
    ctx.startAbility(want).then(() => {
      Nav.toast(`正在打开${name}`);
    }).catch((err: Error) => {
      Nav.toast(`无法打开${name}，链接：${url}`);
    });
  }

  @Builder
  navChip(link: NavLink) {
    Row() {
      Icon({ name: 'map-pin', iconSize: 14, tint: colors(this.theme).primary })
      Text(link.name)
        .fontSize(FONT_SM)
        .fontWeight(FontWeight.Medium)
        .fontColor(colors(this.theme).primary)
        .margin({ left: 4 })
    }
    .padding({ left: SPACE_MD, right: SPACE_MD, top: SPACE_SM, bottom: SPACE_SM })
    .backgroundColor(colors(this.theme).primarySoft)
    .borderRadius(RADIUS_PILL)
    .margin({ right: SPACE_SM, bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.openNav(link.name, link.url))
  }

  build() {
    Column() {
      PageHeader({
        title: '项目位置',
        subtitle: `所属项目：${this.projectName()}`,
        rightText: this.hasPending ? '保存' : '',
        onRight: () => this.savePending(),
      })

      Scroll() {
        Column() {
          // 01 定位
          SectionTitle({ text: '获取当前位置' })
          Column() {
            Card() {
              Column() {
                Text('定位会在本机完成，坐标只保存在时迹里；地址由网络逆地理服务解析，可能只到城市级别。')
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted2)
                  .lineHeight(18)

                PrimaryButton({
                  text: this.locating ? '正在定位…' : '获取当前位置',
                  disabled: this.locating,
                  onTap: () => {
                    this.locateNow();
                  },
                })
                  .margin({ top: SPACE_MD })

                if (this.message !== '') {
                  Text(this.message)
                    .fontSize(FONT_SM)
                    .fontColor(this.messageError ? colors(this.theme).accent : colors(this.theme).muted)
                    .width('100%')
                    .margin({ top: SPACE_SM })
                }

                if (this.hasPending) {
                  Column() {
                    Row() {
                      Text('待保存的坐标')
                        .fontSize(FONT_XS)
                        .fontColor(colors(this.theme).muted)
                      Blank()
                      Text(this.pendingTime())
                        .fontSize(FONT_XS)
                        .fontColor(colors(this.theme).muted2)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Text(this.pendingCoords())
                      .fontSize(FONT_LG)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(colors(this.theme).ink)
                      .margin({ top: SPACE_XS })
                      .width('100%')

                    Column() {
                      FormField({ label: '地址（可修改）', hint: '留空也可以保存，导航时会显示为「项目位置」。' }) {
                        AppTextInput({
                          value: this.pendingAddress,
                          placeholder: '例如：杭州市西湖区文三路 100 号',
                          maxLength: PROJECT_LOCATION_MAX_ADDRESS,
                          onChange: (value: string) => {
                            this.pendingAddress = value;
                          },
                        })
                      }
                    }
                    .width('100%')
                    .margin({ top: SPACE_MD, bottom: SPACE_SM })

                    PrimaryButton({
                      text: '保存位置',
                      onTap: () => this.savePending(),
                    })

                    Column() {
                      GhostButton({
                        text: '放弃本次定位',
                        onTap: () => this.discardPending(),
                      })
                    }
                    .width('100%')
                    .margin({ top: SPACE_SM })
                  }
                  .width('100%')
                  .padding(SPACE_MD)
                  .margin({ top: SPACE_MD })
                  .backgroundColor(colors(this.theme).bgSoft)
                  .borderRadius(RADIUS_MD)
                  .alignItems(HorizontalAlign.Start)
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
          }
          .width('100%')

          // 02 已保存的位置
          Column() {
            SectionTitle({ text: '已保存的位置' })
            Column() {
              Card() {
                if (this.saved() === null) {
                  Column() {
                    Row() {
                      Icon({ name: 'map-pin', iconSize: 20, tint: colors(this.theme).muted2 })
                      Text('还没有记录位置')
                        .fontSize(FONT_MD)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(colors(this.theme).ink)
                        .margin({ left: SPACE_SM })
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Text('点上方「获取当前位置」，把项目所在地记下来，之后就能一键唤起地图导航。')
                      .fontSize(FONT_XS)
                      .fontColor(colors(this.theme).muted2)
                      .lineHeight(18)
                      .margin({ top: SPACE_SM })
                      .width('100%')
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                } else {
                  Column() {
                    Text(ProjectGeo.addressLabel(this.saved() as ProjectLocation))
                      .fontSize(FONT_LG)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(colors(this.theme).ink)
                      .width('100%')

                    Row() {
                      Text(this.savedCoords())
                        .fontSize(FONT_SM)
                        .fontColor(colors(this.theme).muted)
                      Blank()
                      if (this.savedTime() !== '') {
                        Text(`记录于 ${this.savedTime()}`)
                          .fontSize(FONT_XS)
                          .fontColor(colors(this.theme).muted2)
                      }
                    }
                    .width('100%')
                    .margin({ top: SPACE_XS })
                    .alignItems(VerticalAlign.Center)

                    Text('导航到此处')
                      .fontSize(FONT_XS)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(colors(this.theme).muted)
                      .margin({ top: SPACE_LG, bottom: SPACE_SM })
                      .width('100%')

                    Flex({ wrap: FlexWrap.Wrap }) {
                      ForEach(
                        this.navLinks(),
                        (link: NavLink, index: number) => {
                          this.navChip(link)
                        },
                        (link: NavLink, index: number) => `nav-${index}-${link.name}-${link.url}`,
                      )
                    }
                    .width('100%')

                    Text('需要安装对应地图应用；未安装时会尝试用浏览器打开网页版。')
                      .fontSize(FONT_XS)
                      .fontColor(colors(this.theme).muted2)
                      .margin({ top: SPACE_XS })
                      .width('100%')

                    Column() {
                      GhostButton({
                        text: '清除位置',
                        danger: true,
                        onTap: () => this.clearSaved(),
                      })
                    }
                    .width('100%')
                    .margin({ top: SPACE_LG })
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                }
              }
            }
            .width('100%')
          }
          .width('100%')
          .margin({ top: SPACE_XL })

          Text('位置信息仅用于项目导航展示，不会上传到同步服务器以外的任何服务。')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: SPACE_LG })
        }
        .width('100%')
        .padding({ left: SPACE_LG, right: SPACE_LG, top: SPACE_MD, bottom: SPACE_XXL })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(colors(this.theme).bg)
  }
}
