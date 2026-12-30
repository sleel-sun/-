import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { confirmAction, Nav } from '../common/Nav';
import {
  AppTextArea,
  AppTextInput,
  Card,
  ChoiceChip,
  FormField,
  GhostButton,
  Icon,
  ListRow,
  Pill,
  PrimaryButton,
  SectionTitle,
  Segmented,
} from '../common/Components';
import {
  colors,
  FONT_LG,
  FONT_MD,
  FONT_SM,
  FONT_XS,
  FONT_XXL,
  RADIUS_MD,
  SPACE_LG,
  SPACE_MD,
  SPACE_SM,
  SPACE_XL,
  SPACE_XS,
  SPACE_XXL,
  themeColors,
} from '../common/Theme';
import { SettingsPatch, Store } from '../core/Store';
import {
  AI_DEFAULT_BASE_URL,
  AI_DEFAULT_MODEL,
  AiSettings,
  AppState,
  DEFAULT_PLACE,
  Place,
  REMINDER_OPTIONS,
  ReminderOption,
} from '../core/Models';
import { hasKey, parseJsonObject, rec, stringify } from '../core/Json';
import { emptyState, normalizeState } from '../core/Normalize';
import { seedState } from '../core/Seed';
import { applySyncedState, buildSyncedState, mergeSyncStates } from '../core/SyncMerge';
import { AuthResult, Sync, SyncSession } from '../core/Sync';
import { Weather } from '../core/Weather';
import { AiClient } from '../core/AiClient';
import { Reminders } from '../core/Reminders';
import { GeoPoint, ProjectGeo } from '../core/ProjectGeo';

const APP_VERSION: string = '2.7.0';

interface SyncPushBody {
  state: Record<string, Object>;
  files: Record<string, Object>;
}

// 设置：外观、日程与提醒、天气、AI、数据备份、账号与同步、关于
@Component
export struct SettingsPage {
  @StorageLink('theme') theme: string = 'light';
  @StorageLink('storeVersion') storeVersion: number = 0;

  // 月度预算
  @State budgetText: string = '';
  // 天气
  @State cityInput: string = '';
  @State weatherBusy: boolean = false;
  @State weatherMessage: string = '';
  @State weatherMessageError: boolean = false;
  // 提醒
  @State notifyMessage: string = '';
  // AI
  @State aiBaseUrl: string = '';
  @State aiModel: string = '';
  @State aiApiKey: string = '';
  @State aiTesting: boolean = false;
  @State aiMessage: string = '';
  @State aiMessageError: boolean = false;
  // 数据
  @State showImport: boolean = false;
  @State importText: string = '';
  @State importMessage: string = '';
  @State importMessageError: boolean = false;
  @State exportMessage: string = '';
  @State dataBusy: boolean = false;
  // 同步
  @State serverUrl: string = '';
  @State username: string = '';
  @State password: string = '';
  @State loggedIn: boolean = false;
  @State sessionUsername: string = '';
  @State sessionServer: string = '';
  @State lastSyncText: string = '';
  @State syncBusy: boolean = false;
  @State syncMessage: string = '';
  @State syncMessageError: boolean = false;

  private budgetLoaded: boolean = false;
  private aiLoaded: boolean = false;

  aboutToAppear(): void {
    this.loadLocalFields();
    this.loadSession();
  }

  private loadLocalFields(): void {
    if (!this.budgetLoaded) {
      const budget: number = Store.state.settings.monthlyBudget;
      this.budgetText = budget > 0 ? `${budget}` : '';
      this.budgetLoaded = true;
    }
    if (!this.aiLoaded) {
      const ai: AiSettings = Store.state.settings.ai;
      this.aiBaseUrl = ai.baseUrl;
      this.aiModel = ai.model;
      this.aiApiKey = ai.apiKey;
      this.aiLoaded = true;
    }
  }

  private loadSession(): void {
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      return;
    }
    const session: SyncSession = Sync.load(ctx);
    this.sessionServer = session.serverUrl;
    this.sessionUsername = session.username;
    this.loggedIn = session.token !== '';
    if (session.token !== '') {
      this.serverUrl = session.serverUrl;
      this.username = session.username;
    }
  }

  private nowText(): string {
    const d: Date = new Date();
    const mm: string = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    const hh: string = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    return `${d.getMonth() + 1}-${d.getDate()} ${hh}:${mm}`;
  }

  // ---------- 日程与提醒 ----------

  private reminderIndex(value: number | null): number {
    for (let i = 0; i < REMINDER_OPTIONS.length; i++) {
      if (REMINDER_OPTIONS[i].value === value) {
        return i;
      }
    }
    return 0;
  }

  private defaultReminder(): number | null {
    if (this.storeVersion < 0) {
      return null;
    }
    return Store.state.settings.defaultReminder;
  }

  private setDefaultReminder(value: number | null): void {
    const patch: SettingsPatch = { defaultReminder: value };
    Store.updateSettings(patch);
    Nav.toast('默认提醒已更新');
  }

  private saveBudget(): void {
    const text: string = this.budgetText.trim();
    const budget: number = text === '' ? 0 : Number(text);
    if (!Number.isFinite(budget) || budget < 0) {
      Nav.toast('预算请填写不小于 0 的数字');
      return;
    }
    if (budget > 6500) {
      Nav.toast('预算最多支持 6500');
      return;
    }
    const patch: SettingsPatch = { monthlyBudget: budget };
    Store.updateSettings(patch);
    Nav.toast(budget > 0 ? '月度预算已保存' : '已取消月度预算');
  }

  private desktopNotify(): boolean {
    if (this.storeVersion < 0) {
      return false;
    }
    return Store.state.settings.desktopNotify;
  }

  private reminderSound(): boolean {
    if (this.storeVersion < 0) {
      return false;
    }
    return Store.state.settings.reminderSound;
  }

  private toggleNotify(on: boolean): void {
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (!on) {
      const patch: SettingsPatch = { desktopNotify: false };
      Store.updateSettings(patch);
      this.notifyMessage = '';
      return;
    }
    if (ctx === null) {
      Nav.toast('应用尚未就绪，请稍后再试');
      return;
    }
    Reminders.ensurePermission(ctx).then((ok: boolean) => {
      if (!ok) {
        this.notifyMessage = '通知权限未开启，请在系统设置里允许时迹发送通知。';
        Nav.toast('通知权限未开启');
        return;
      }
      this.notifyMessage = '';
      const patch: SettingsPatch = { desktopNotify: true };
      Store.updateSettings(patch);
      Reminders.refresh(ctx);
      Nav.toast('系统通知已开启');
    });
  }

  private toggleSound(on: boolean): void {
    const patch: SettingsPatch = { reminderSound: on };
    Store.updateSettings(patch);
    if (on) {
      const ctx: common.UIAbilityContext | null = Store.appContext;
      if (ctx !== null) {
        Reminders.playSoundAsync(ctx);
      }
    }
  }

  // ---------- 天气 ----------

  private weatherName(): string {
    if (this.storeVersion < 0) {
      return DEFAULT_PLACE.name;
    }
    const place: Place | null = Store.state.settings.weather;
    return place !== null ? place.name : DEFAULT_PLACE.name;
  }

  private weatherIsAuto(): boolean {
    if (this.storeVersion < 0) {
      return false;
    }
    const place: Place | null = Store.state.settings.weather;
    return place !== null && place.auto;
  }

  private weatherIsDefault(): boolean {
    if (this.storeVersion < 0) {
      return true;
    }
    return Store.state.settings.weather === null;
  }

  private setWeatherMessage(text: string, error: boolean): void {
    this.weatherMessage = text;
    this.weatherMessageError = error;
  }

  private async saveCity(): Promise<void> {
    if (this.weatherBusy) {
      return;
    }
    const name: string = this.cityInput.trim();
    if (name.length === 0) {
      this.setWeatherMessage('请输入城市名，例如：杭州。', true);
      return;
    }
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      this.setWeatherMessage('应用尚未就绪，请稍后再试。', true);
      return;
    }
    this.weatherBusy = true;
    this.setWeatherMessage(`正在查找「${name}」…`, false);
    try {
      const place: Place = await Weather.geocode(ctx, name);
      const patch: SettingsPatch = { weather: place };
      Store.updateSettings(patch);
      this.cityInput = '';
      this.setWeatherMessage(`已设置为 ${place.name}，首页天气会按该城市刷新。`, false);
      Nav.toast('天气位置已更新');
    } catch (e) {
      this.setWeatherMessage(String(e), true);
    }
    this.weatherBusy = false;
  }

  private async useCurrentLocation(): Promise<void> {
    if (this.weatherBusy) {
      return;
    }
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      this.setWeatherMessage('应用尚未就绪，请稍后再试。', true);
      return;
    }
    this.weatherBusy = true;
    this.setWeatherMessage('正在获取当前位置…', false);
    try {
      const granted: boolean = await ProjectGeo.requestPermission(ctx);
      if (!granted) {
        this.setWeatherMessage('定位权限未开启，请在系统设置里允许时迹使用位置。', true);
        this.weatherBusy = false;
        return;
      }
      const point: GeoPoint = await ProjectGeo.locate(ctx);
      const city: string = await Weather.reverseGeocode(ctx, point.latitude, point.longitude);
      const place: Place = {
        name: city !== '' ? city : '当前位置',
        latitude: point.latitude,
        longitude: point.longitude,
        auto: true,
      };
      const patch: SettingsPatch = { weather: place };
      Store.updateSettings(patch);
      this.setWeatherMessage(`已切换为当前位置：${place.name}。`, false);
      Nav.toast('天气位置已切换为当前位置');
    } catch (e) {
      this.setWeatherMessage(String(e), true);
    }
    this.weatherBusy = false;
  }

  private resetWeather(): void {
    const patch: SettingsPatch = { weather: null };
    Store.updateSettings(patch);
    this.setWeatherMessage(`已恢复默认城市：${DEFAULT_PLACE.name}。`, false);
    Nav.toast('已恢复默认天气位置');
  }

  // ---------- AI ----------

  private setAiMessage(text: string, error: boolean): void {
    this.aiMessage = text;
    this.aiMessageError = error;
  }

  private saveAi(): void {
    const ai: AiSettings = {
      baseUrl: this.aiBaseUrl.trim(),
      model: this.aiModel.trim(),
      apiKey: this.aiApiKey.trim(),
    };
    const patch: SettingsPatch = { ai: ai };
    Store.updateSettings(patch);
    this.setAiMessage('AI 设置已保存。', false);
    Nav.toast('AI 设置已保存');
  }

  private async testAi(): Promise<void> {
    if (this.aiTesting) {
      return;
    }
    const settings: AiSettings = {
      baseUrl: this.aiBaseUrl.trim(),
      model: this.aiModel.trim(),
      apiKey: this.aiApiKey.trim(),
    };
    if (settings.baseUrl === '' || settings.model === '') {
      this.setAiMessage('请先填写接口地址与模型名称。', true);
      return;
    }
    this.aiTesting = true;
    this.setAiMessage('正在连接模型服务…', false);
    try {
      const reply: string = await AiClient.testConnection(settings);
      this.setAiMessage(reply !== '' ? `连接成功，模型回复：${reply}` : '连接成功。', false);
    } catch (e) {
      this.setAiMessage(String(e), true);
    }
    this.aiTesting = false;
  }

  // ---------- 数据 ----------

  private countText(): string {
    if (this.storeVersion < 0) {
      return '';
    }
    return `项目 ${Store.state.projects.length} · 日程 ${Store.state.events.length} · 账目 ${Store.state.transactions.length} · 笔记 ${Store.state.notes.length}`;
  }

  private exportData(): void {
    if (this.dataBusy) {
      return;
    }
    const text: string = stringify(Store.state);
    this.dataBusy = true;
    this.exportMessage = '正在生成备份…';
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.exportMessage = `备份已复制到剪贴板（${text.length} 字符），粘贴到备忘录或电脑即可保存。`;
        Nav.toast('备份已复制到剪贴板');
      }).catch((err: Error) => {
        this.exportMessage = `复制到剪贴板失败：${String(err)}`;
      });
    } catch (e) {
      this.exportMessage = `生成备份失败：${String(e)}`;
    }
    this.dataBusy = false;
  }

  private toggleImport(): void {
    this.showImport = !this.showImport;
    if (this.showImport) {
      this.importMessage = '';
      this.importMessageError = false;
    }
  }

  private importData(): void {
    if (this.dataBusy) {
      return;
    }
    const text: string = this.importText.trim();
    if (text.length === 0) {
      this.importMessage = '请先粘贴备份 JSON 文本。';
      this.importMessageError = true;
      return;
    }
    const record: Record<string, Object> | null = parseJsonObject(text);
    if (record === null) {
      this.importMessage = '这段文本不是有效的 JSON 对象。';
      this.importMessageError = true;
      return;
    }
    const looksValid: boolean = hasKey(record, 'projects') || hasKey(record, 'events') ||
      hasKey(record, 'transactions') || hasKey(record, 'notes') || hasKey(record, 'settings');
    if (!looksValid) {
      this.importMessage = '这不是时迹的备份：缺少项目 / 日程 / 账目 / 笔记字段。';
      this.importMessageError = true;
      return;
    }
    const next: AppState = normalizeState(record);
    confirmAction('导入备份', '导入会整库替换当前的项目、日程、账目与笔记，确定继续吗？', '导入')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.importState(next);
        this.importText = '';
        this.showImport = false;
        this.importMessage = '';
        this.importMessageError = false;
        this.exportMessage = '备份已导入，数据已整库替换。';
        Nav.toast('备份已导入');
      });
  }

  private restoreSeed(): void {
    if (this.dataBusy) {
      return;
    }
    confirmAction('恢复示例数据', '用示例项目、日程、账目和笔记替换当前内容，适合重新体验。确定继续吗？', '恢复')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        Store.importState(seedState());
        this.exportMessage = '已恢复示例数据。';
        this.importMessage = '';
        Nav.toast('已恢复示例数据');
      });
  }

  private clearAll(): void {
    if (this.dataBusy) {
      return;
    }
    confirmAction('清空全部数据', '删除全部项目、日程、账目与笔记（保留外观、预算与 AI 设置）。此操作不可撤销，确定继续吗？', '清空')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        const next: AppState = emptyState(Store.state.settings);
        Store.importState(next);
        this.exportMessage = '已清空全部数据。';
        this.importMessage = '';
        Nav.toast('已清空全部数据');
      });
  }

  // ---------- 同步 ----------

  private setSyncMessage(text: string, error: boolean): void {
    this.syncMessage = text;
    this.syncMessageError = error;
  }

  private async auth(mode: string): Promise<void> {
    if (this.syncBusy) {
      return;
    }
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      this.setSyncMessage('应用尚未就绪，请稍后再试。', true);
      return;
    }
    const base: string | null = Sync.normalizeServerUrl(this.serverUrl);
    if (base === null) {
      this.setSyncMessage('服务器地址格式不正确，请填写 http(s):// 开头的地址。', true);
      return;
    }
    if (base === '') {
      this.setSyncMessage('请填写同步服务器地址。', true);
      return;
    }
    const invalid: string = Sync.validateAccountInput(this.username, this.password);
    if (invalid !== '') {
      this.setSyncMessage(invalid, true);
      return;
    }
    this.syncBusy = true;
    this.setSyncMessage(mode === 'register' ? '正在注册并登录…' : '正在登录…', false);
    try {
      const result: AuthResult = mode === 'register'
        ? await Sync.register(base, this.username, this.password)
        : await Sync.login(base, this.username, this.password);
      const session: SyncSession = {
        serverUrl: base,
        token: result.token,
        username: result.username,
      };
      Sync.save(ctx, session);
      this.sessionServer = session.serverUrl;
      this.sessionUsername = session.username;
      this.loggedIn = true;
      this.password = '';
      this.setSyncMessage('登录成功，正在首次同步…', false);
      this.syncBusy = false;
      await this.syncNow();
    } catch (e) {
      this.syncBusy = false;
      this.setSyncMessage(Sync.describeError(e as Error), true);
    }
  }

  private async syncNow(): Promise<void> {
    if (this.syncBusy) {
      return;
    }
    const ctx: common.UIAbilityContext | null = Store.appContext;
    if (ctx === null) {
      this.setSyncMessage('应用尚未就绪，请稍后再试。', true);
      return;
    }
    const session: SyncSession = Sync.load(ctx);
    if (session.token === '' || session.serverUrl === '') {
      this.setSyncMessage('请先登录同步账号。', true);
      return;
    }
    this.syncBusy = true;
    this.setSyncMessage('正在同步…', false);
    try {
      const cloudRaw: Record<string, Object> = await Sync.fetchCloudState(session.serverUrl, session.token);
      const cloudStateRaw: Record<string, Object> | null = rec(cloudRaw, 'state');
      const cloudState: AppState | null = cloudStateRaw !== null ? normalizeState(cloudStateRaw) : null;
      let merged: AppState = Store.state;
      if (cloudState !== null) {
        merged = mergeSyncStates(Store.state, cloudState);
      }
      const syncedPayload: Record<string, Object> = buildSyncedState(merged);
      const files: Record<string, Object> = {};
      const body: SyncPushBody = { state: syncedPayload, files: files };
      const saved: Record<string, Object> = await Sync.pushCloudState(session.serverUrl, session.token, body);
      const savedStateRaw: Record<string, Object> | null = rec(saved, 'state');
      const finalCloud: AppState | null = savedStateRaw !== null ? normalizeState(savedStateRaw) : cloudState;
      if (finalCloud !== null) {
        const next: AppState = applySyncedState(Store.state, finalCloud);
        Store.replaceState(next);
      }
      this.lastSyncText = this.nowText();
      this.setSyncMessage(`同步完成 · ${this.nowText()}`, false);
      Nav.toast('同步完成');
    } catch (e) {
      this.setSyncMessage(Sync.describeError(e as Error), true);
    }
    this.syncBusy = false;
  }

  private logout(): void {
    confirmAction('退出登录', '退出后本机数据会保留，但不会再自动同步。确定退出吗？', '退出')
      .then((ok: boolean) => {
        if (!ok) {
          return;
        }
        const ctx: common.UIAbilityContext | null = Store.appContext;
        if (ctx !== null) {
          const session: SyncSession = Sync.load(ctx);
          if (session.token !== '' && session.serverUrl !== '') {
            Sync.logout(session.serverUrl, session.token);
          }
          Sync.clear(ctx);
        }
        this.loggedIn = false;
        this.sessionServer = '';
        this.sessionUsername = '';
        this.lastSyncText = '';
        this.password = '';
        this.setSyncMessage('已退出登录，本机数据保持不变。', false);
        Nav.toast('已退出登录');
      });
  }

  // ---------- 通用小部件 ----------

  @Builder
  hintText(text: string) {
    Text(text)
      .fontSize(FONT_XS)
      .fontColor(colors(this.theme).muted2)
      .lineHeight(18)
      .width('100%')
      .margin({ top: SPACE_SM })
  }

  @Builder
  switchRow(label: string, hint: string, isOn: boolean, enabled: boolean, kind: string) {
    Row() {
      Column() {
        Text(label)
          .fontSize(FONT_MD)
          .fontColor(enabled ? colors(this.theme).ink : colors(this.theme).muted2)
        if (hint !== '') {
          Text(hint)
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(colors(this.theme).primary)
        .enabled(enabled)
        .onChange((on: boolean) => {
          if (kind === 'notify') {
            this.toggleNotify(on);
          } else {
            this.toggleSound(on);
          }
        })
    }
    .width('100%')
    .padding(SPACE_MD)
    .backgroundColor(colors(this.theme).surface)
    .borderRadius(RADIUS_MD)
    .border({ width: 1, color: colors(this.theme).line })
    .margin({ bottom: SPACE_SM })
    .alignItems(VerticalAlign.Center)
  }

  // ---------- 区块：外观（清岚 / 夜岚） ----------

  // 切换外观：写入设置（持久化 + 同步），AppStorage 的 theme 广播后全应用即时刷新
  private selectTheme(next: string): void {
    if (this.theme === next) {
      return;
    }
    Store.updateSettings({ theme: next });
    Nav.toast(next === 'dark' ? '已切换到深色 · 夜岚' : '已切换到浅色 · 清岚');
  }

  // 主题预览小色块：固定使用各自主题的色板，不随当前主题变化
  @Builder
  themePreview(name: string) {
    Row() {
      Column()
        .width(12)
        .height(36)
        .borderRadius(3)
        .backgroundColor(themeColors(name).primary)
      Column() {
        Column()
          .width('100%')
          .height(16)
          .borderRadius(3)
          .backgroundColor(themeColors(name).surface)
          .border({ width: 1, color: themeColors(name).bgSoft })
        Column()
          .width(24)
          .height(10)
          .borderRadius(3)
          .backgroundColor(themeColors(name).accent)
      }
      .layoutWeight(1)
      .height(36)
      .margin({ left: 3 })
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width(62)
    .height(46)
    .padding(5)
    .borderRadius(9)
    .backgroundColor(themeColors(name).bg)
    .border({ width: 1, color: themeColors(name).line })
  }

  @Builder
  themeOption(name: string, title: string, desc: string) {
    Row() {
      this.themePreview(name)
      Column() {
        Text(title)
          .fontSize(FONT_MD)
          .fontWeight(FontWeight.Medium)
          .fontColor(colors(this.theme).ink)
        Text(desc)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted)
          .lineHeight(17)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .margin({ left: SPACE_MD })
      .alignItems(HorizontalAlign.Start)

      Stack() {
        if (this.theme === name) {
          Icon({ name: 'check', iconSize: 12, tint: colors(this.theme).primaryInk, weight: 2.4 })
        }
      }
      .width(22)
      .height(22)
      .borderRadius(11)
      .backgroundColor(this.theme === name ? colors(this.theme).primary : Color.Transparent)
      .border({
        width: 1.5,
        color: this.theme === name ? colors(this.theme).primary : colors(this.theme).lineStrong,
      })
    }
    .width('100%')
    .padding(SPACE_MD)
    .borderRadius(RADIUS_MD)
    .backgroundColor(this.theme === name ? colors(this.theme).primarySoft : colors(this.theme).surface)
    .border({
      width: this.theme === name ? 1.5 : 1,
      color: this.theme === name ? colors(this.theme).primary : colors(this.theme).line,
    })
    .onClick(() => this.selectTheme(name))
  }

  @Builder
  appearanceSection() {
    Column() {
      SectionTitle({ text: '外观' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            this.themeOption('light', '浅色 · 清岚', '米白纸面、墨绿主色，白天清爽柔和')
            Column()
              .width('100%')
              .height(SPACE_SM)
            this.themeOption('dark', '深色 · 夜岚', '低亮墨绿底，夜间专注不刺眼')
            this.hintText('浅色适合白天，深色在晚上更柔和。选择会立即应用并记住。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：日程与提醒 ----------

  @Builder
  scheduleSection() {
    Column() {
      SectionTitle({ text: '日程与提醒' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            FormField({ label: '月度预算', hint: '预算只用于总览与账本的进度提示；填 0 表示不设预算，超支时金额会用朱砂色标出。' }) {
              Row() {
                Column() {
                  AppTextInput({
                    value: this.budgetText,
                    placeholder: '6500',
                    maxLength: 10,
                    onChange: (value: string) => {
                      this.budgetText = value;
                    },
                  })
                }
                .layoutWeight(1)

                Text('保存')
                  .fontSize(FONT_MD)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(colors(this.theme).primary)
                  .padding({ left: SPACE_MD, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
                  .onClick(() => this.saveBudget())
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }

            FormField({ label: '默认提醒', hint: '只影响新建日程时的默认选项；已有日程各自保留原来的提醒。' }) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(
                  REMINDER_OPTIONS,
                  (opt: ReminderOption, index: number) => {
                    Column() {
                      ChoiceChip({
                        text: opt.label,
                        active: this.reminderIndex(this.defaultReminder()) === index,
                        activeColor: colors(this.theme).primary,
                        onTap: () => this.setDefaultReminder(opt.value),
                      })
                    }
                    .margin({ right: SPACE_SM, bottom: SPACE_SM })
                  },
                  (opt: ReminderOption, index: number) =>
                    `dr-${index}-${opt.label}-${this.reminderIndex(this.defaultReminder())}`,
                )
              }
              .width('100%')
            }

            this.switchRow(
              '系统通知',
              '日程到点时用系统通知提醒，需要通知权限。',
              this.desktopNotify(),
              true,
              'notify',
            )

            if (this.notifyMessage !== '') {
              Text(this.notifyMessage)
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).accent)
                .width('100%')
                .margin({ bottom: SPACE_SM })
            }

            this.switchRow(
              '「落印」提示音',
              this.desktopNotify() ? '提醒通知到达时播放品牌提示音。' : '开启系统通知后可设置品牌提示音。',
              this.reminderSound(),
              this.desktopNotify(),
              'sound',
            )

            this.hintText('通知与提示音只在本机生效，不会同步到其他设备。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：天气 ----------

  @Builder
  weatherSection() {
    Column() {
      SectionTitle({ text: '天气' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            Row() {
              Column() {
                Text('当前城市')
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted)
                Text(this.weatherName())
                  .fontSize(FONT_LG)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(colors(this.theme).ink)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (this.weatherIsDefault()) {
                Pill({ text: '默认', tint: colors(this.theme).muted, bg: colors(this.theme).bgSoft })
              } else if (this.weatherIsAuto()) {
                Pill({ text: '当前位置', tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft })
              } else {
                Pill({ text: '手动设置', tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Column() {
              FormField({ label: '按城市搜索', hint: '输入城市名后点保存；留空保存即恢复默认城市。' }) {
                Row() {
                  Column() {
                    AppTextInput({
                      value: this.cityInput,
                      placeholder: '输入城市名，例如：杭州',
                      maxLength: 40,
                      onChange: (value: string) => {
                        this.cityInput = value;
                      },
                    })
                  }
                  .layoutWeight(1)

                  Text(this.weatherBusy ? '查找中…' : '保存')
                    .fontSize(FONT_MD)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.weatherBusy ? colors(this.theme).muted2 : colors(this.theme).primary)
                    .padding({ left: SPACE_MD, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
                    .onClick(() => {
                      if (this.cityInput.trim() === '') {
                        this.resetWeather();
                        return;
                      }
                      this.saveCity();
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
            }
            .width('100%')
            .margin({ top: SPACE_MD })

            Row() {
              Column() {
                GhostButton({
                  text: this.weatherBusy ? '定位中…' : '使用当前位置',
                  onTap: () => {
                    this.useCurrentLocation();
                  },
                })
              }
              .layoutWeight(1)
              .margin({ right: SPACE_SM })

              Column() {
                GhostButton({
                  text: '恢复默认（北京）',
                  onTap: () => this.resetWeather(),
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.weatherMessage !== '') {
              Text(this.weatherMessage)
                .fontSize(FONT_SM)
                .fontColor(this.weatherMessageError ? colors(this.theme).accent : colors(this.theme).muted)
                .width('100%')
                .margin({ top: SPACE_SM })
            }

            this.hintText('「使用当前位置」按设备定位显示当地天气；首次打开且未设置城市时也会自动定位一次。天气数据来自 Open-Meteo。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：AI 助手 ----------

  @Builder
  aiSection() {
    Column() {
      SectionTitle({ text: 'AI 助手' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            FormField({ label: '接口地址', hint: 'OpenAI 兼容的 /chat/completions 接口；留空表示不使用 AI。' }) {
              AppTextInput({
                value: this.aiBaseUrl,
                placeholder: AI_DEFAULT_BASE_URL,
                maxLength: 200,
                onChange: (value: string) => {
                  this.aiBaseUrl = value;
                },
              })
            }

            FormField({ label: '模型', hint: '例如 gpt-4o-mini、deepseek-chat、qwen-plus。' }) {
              AppTextInput({
                value: this.aiModel,
                placeholder: AI_DEFAULT_MODEL,
                maxLength: 80,
                onChange: (value: string) => {
                  this.aiModel = value;
                },
              })
            }

            FormField({ label: 'API Key', hint: '只保存在本机，不参与同步，也不会写入备份。' }) {
              AppTextInput({
                value: this.aiApiKey,
                placeholder: 'sk-…（可选，只保存在本机）',
                inputType: InputType.Password,
                maxLength: 200,
                onChange: (value: string) => {
                  this.aiApiKey = value;
                },
              })
            }

            Row() {
              Column() {
                PrimaryButton({
                  text: '保存 AI 设置',
                  onTap: () => this.saveAi(),
                })
              }
              .layoutWeight(1)
              .margin({ right: SPACE_SM })

              Column() {
                GhostButton({
                  text: this.aiTesting ? '测试中…' : '测试连接',
                  onTap: () => {
                    this.testAi();
                  },
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.aiMessage !== '') {
              Text(this.aiMessage)
                .fontSize(FONT_SM)
                .fontColor(this.aiMessageError ? colors(this.theme).accent : colors(this.theme).muted)
                .width('100%')
                .margin({ top: SPACE_SM })
            }

            this.hintText('支持 OpenAI 兼容接口；接口地址与模型留空表示不使用 AI。API Key 只保存在本机，不参与同步。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：数据与备份 ----------

  @Builder
  dataSection() {
    Column() {
      SectionTitle({ text: '数据与备份' })
      Column() {
        Card({ cardPadding: SPACE_SM }) {
          Column() {
            Row() {
              Text('本机数据')
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted)
              Blank()
              Text(this.countText())
                .fontSize(FONT_XS)
                .fontColor(colors(this.theme).muted2)
            }
            .width('100%')
            .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_SM, bottom: SPACE_SM })
            .alignItems(VerticalAlign.Center)

            ListRow({
              icon: 'download',
              iconTint: colors(this.theme).primary,
              title: '导出 JSON 备份',
              subtitle: '把当前数据复制成 JSON 文本，粘贴到备忘录或电脑即可保存。',
              showChevron: false,
              showDivider: true,
              onTap: () => this.exportData(),
            })

            ListRow({
              icon: 'upload',
              iconTint: colors(this.theme).primary,
              title: '导入备份',
              subtitle: '粘贴 JSON 备份文本，确认后整库替换；文本必须是有效的时迹备份。',
              showChevron: false,
              showDivider: true,
              onTap: () => this.toggleImport(),
            })

            if (this.showImport) {
              Column() {
                AppTextArea({
                  value: this.importText,
                  placeholder: '把备份 JSON 全文粘贴到这里…',
                  minHeight: 120,
                  maxLength: 400000,
                  onChange: (value: string) => {
                    this.importText = value;
                  },
                })

                Row() {
                  Column() {
                    PrimaryButton({
                      text: '导入这份备份',
                      onTap: () => this.importData(),
                    })
                  }
                  .layoutWeight(1)
                  .margin({ right: SPACE_SM })

                  Column() {
                    GhostButton({
                      text: '收起',
                      onTap: () => this.toggleImport(),
                    })
                  }
                  .layoutWeight(1)
                }
                .width('100%')
                .margin({ top: SPACE_SM })
                .alignItems(VerticalAlign.Center)

                if (this.importMessage !== '') {
                  Text(this.importMessage)
                    .fontSize(FONT_SM)
                    .fontColor(this.importMessageError ? colors(this.theme).accent : colors(this.theme).muted)
                    .width('100%')
                    .margin({ top: SPACE_SM })
                }
              }
              .width('100%')
              .padding({ left: SPACE_SM, right: SPACE_SM, bottom: SPACE_MD, top: SPACE_SM })
              .alignItems(HorizontalAlign.Start)
            }

            ListRow({
              icon: 'rotate',
              iconTint: colors(this.theme).primary,
              title: '恢复示例数据',
              subtitle: '用示例项目、日程、账目和笔记替换当前内容，适合重新体验。',
              showChevron: false,
              showDivider: true,
              onTap: () => this.restoreSeed(),
            })

            ListRow({
              icon: 'trash',
              iconTint: colors(this.theme).accent,
              title: '清空全部数据',
              subtitle: '删除全部项目、日程、账目与笔记，操作前会再次确认。',
              showChevron: false,
              onTap: () => this.clearAll(),
            })

            if (this.exportMessage !== '') {
              Text(this.exportMessage)
                .fontSize(FONT_SM)
                .fontColor(colors(this.theme).muted)
                .width('100%')
                .padding({ left: SPACE_SM, right: SPACE_SM, top: SPACE_SM })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')

      this.hintText('备份包含项目、日程、账目、笔记与设置（不含 API Key）；导入会整库替换并生成同步墓碑。')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：账号与同步 ----------

  @Builder
  syncSection() {
    Column() {
      SectionTitle({ text: '账号与同步' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            if (this.loggedIn) {
              Row() {
                Column() {
                  Text('已连接云端')
                    .fontSize(FONT_MD)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(colors(this.theme).ink)
                  Text('项目、日程、账目、笔记与设置按修订号合并同步，删除也会同步。')
                    .fontSize(FONT_XS)
                    .fontColor(colors(this.theme).muted)
                    .lineHeight(17)
                    .margin({ top: 4 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Pill({ text: '已登录', tint: colors(this.theme).green, bg: colors(this.theme).primarySoft })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Column() {
                Row() {
                  Text('当前账号')
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).muted)
                  Blank()
                  Text(this.sessionUsername)
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).ink)
                }
                .width('100%')

                Row() {
                  Text('同步服务器')
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).muted)
                  Blank()
                  Text(this.sessionServer)
                    .fontSize(FONT_SM)
                    .fontColor(colors(this.theme).ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '68%' })
                }
                .width('100%')
                .margin({ top: SPACE_SM })
                .alignItems(VerticalAlign.Center)

                if (this.lastSyncText !== '') {
                  Row() {
                    Text('最近同步')
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).muted)
                    Blank()
                    Text(this.lastSyncText)
                      .fontSize(FONT_SM)
                      .fontColor(colors(this.theme).ink)
                  }
                  .width('100%')
                  .margin({ top: SPACE_SM })
                }
              }
              .width('100%')
              .padding(SPACE_MD)
              .backgroundColor(colors(this.theme).bgSoft)
              .borderRadius(RADIUS_MD)
              .margin({ top: SPACE_MD })

              Column() {
                PrimaryButton({
                  text: this.syncBusy ? '正在同步…' : '立即同步',
                  disabled: this.syncBusy,
                  onTap: () => {
                    this.syncNow();
                  },
                })
              }
              .width('100%')
              .margin({ top: SPACE_MD })

              Column() {
                GhostButton({
                  text: '退出登录',
                  danger: true,
                  onTap: () => this.logout(),
                })
              }
              .width('100%')
              .margin({ top: SPACE_SM })
            } else {
              FormField({ label: '同步服务器', hint: '填写自建时迹同步服务的地址，例如 https://shiji.example.com' }) {
                AppTextInput({
                  value: this.serverUrl,
                  placeholder: 'https://shiji.example.com',
                  maxLength: 200,
                  onChange: (value: string) => {
                    this.serverUrl = value;
                  },
                })
              }

              FormField({ label: '用户名', hint: '2–24 位，可用中文、字母、数字、下划线或短横线。' }) {
                AppTextInput({
                  value: this.username,
                  placeholder: '2–24 位，可用中文、字母、数字、_ 或 -',
                  maxLength: 24,
                  onChange: (value: string) => {
                    this.username = value;
                  },
                })
              }

              FormField({ label: '密码', hint: '至少 8 位；只用于登录，不会保存在本机。' }) {
                AppTextInput({
                  value: this.password,
                  placeholder: '至少 8 位',
                  inputType: InputType.Password,
                  maxLength: 128,
                  onChange: (value: string) => {
                    this.password = value;
                  },
                })
              }

              Row() {
                Column() {
                  PrimaryButton({
                    text: this.syncBusy ? '处理中…' : '登录',
                    disabled: this.syncBusy,
                    onTap: () => {
                      this.auth('login');
                    },
                  })
                }
                .layoutWeight(1)
                .margin({ right: SPACE_SM })

                Column() {
                  GhostButton({
                    text: '注册并登录',
                    onTap: () => {
                      this.auth('register');
                    },
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }

            if (this.syncMessage !== '') {
              Text(this.syncMessage)
                .fontSize(FONT_SM)
                .fontColor(this.syncMessageError ? colors(this.theme).accent : colors(this.theme).muted)
                .width('100%')
                .margin({ top: SPACE_SM })
            }

            this.hintText('登录或注册后会自动进行首次同步；之后可随时点「立即同步」合并本机与云端。还没有账号时先注册，再到其他设备登录同一账号。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  // ---------- 区块：关于 ----------

  @Builder
  aboutSection() {
    Column() {
      SectionTitle({ text: '关于' })
      Column() {
        Card({ cardPadding: SPACE_LG }) {
          Column() {
            Row() {
              Column() {
                Text('时迹')
                  .fontSize(FONT_LG)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(colors(this.theme).ink)
                Text('把日子过成自己的样子')
                  .fontSize(FONT_XS)
                  .fontColor(colors(this.theme).muted)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Pill({ text: `v${APP_VERSION}`, tint: colors(this.theme).primary, bg: colors(this.theme).primarySoft })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            this.hintText('项目、日程、账目、笔记、农历与天气都在本机完成；同步只在登录账号后发生。')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .margin({ bottom: SPACE_XL })
  }

  build() {
    Scroll() {
      Column() {
        // 页面标题（宿主只提供返回栏）
        Column() {
          Text('SETTINGS')
            .fontSize(FONT_XS)
            .fontColor(colors(this.theme).muted2)
            .letterSpacing(1.6)
          Text('设置')
            .fontSize(FONT_XXL)
            .fontWeight(FontWeight.Bold)
            .fontColor(colors(this.theme).ink)
            .margin({ top: 4 })
          Text('外观、提醒、天气、AI、备份与同步都在这里。')
            .fontSize(FONT_SM)
            .fontColor(colors(this.theme).muted)
            .margin({ top: SPACE_XS })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: SPACE_SM, bottom: SPACE_LG })

        this.appearanceSection()
        this.scheduleSection()
        this.weatherSection()
        this.aiSection()
        this.dataSection()
        this.syncSection()
        this.aboutSection()

        Text(`时迹 ${APP_VERSION} · 把日子过成自己的样子`)
          .fontSize(FONT_XS)
          .fontColor(colors(this.theme).muted2)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: SPACE_XXL })
      }
      .width('100%')
      .padding({ left: SPACE_LG, right: SPACE_LG, bottom: SPACE_XXL })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .align(Alignment.Top)
  }
}
