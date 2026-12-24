# 落印 · 时迹品牌提醒音

> 一声落印，把时间按在纸上。

「落印」是时迹唯一的提醒音，也是「时印」标识在听觉上的对应物：**印面先落下，三个音才依次浮起**。它不是一段旋律，而是三个动作——落下、显形、点定。

![落印声音品牌卡](../../docs/brand/sound-card.png)

## 为什么是「落印」

- **先有动作，再有声音**：0.00 秒的低频闷响是印面压在纸上；0.10 秒后 D5、A5、D6 三枚清音才依次出现，对应「时」「迹」「点」。听到声音时，动作已经完成。
- **开放五度，不站队**：D–A–D 只有纯五度和八度，没有三度，因此既不大调也不小调；它适合提醒，不替用户决定情绪。D5、A5、D6 正好是同一个「时」字的三个笔画。
- **朱砂只响一次**：0.49 秒的 D6 是整段声音的朱砂点——短、亮、带一点 D7 余辉；之后不再出现新的音，只留余音慢慢淡出。
- **留白收尾**：1.55 秒总长，最后 0.45 秒只剩余音。提醒音不追着人跑，落完就走。

## 时间线

| 时间 | 声音 | 音高 | 听觉角色 |
| --- | --- | --- | --- |
| 0.00 s | 印面 | D3 · 146.8 Hz | 落纸的闷响，带一点纸面摩擦噪声 |
| 0.10 s | 时 | D5 · 587.3 Hz | 第一笔，五度上行 |
| 0.29 s | 迹 | A5 · 880 Hz | 第二笔，五度落定 |
| 0.49 s | 点 | D6 · 1174.7 Hz | 朱砂点；0.515 s 叠入 D7 余辉 |
| 0.50–1.55 s | 收 | — | 泛音衰减，160 ms 淡出至静 |

三个主音各自用四层正弦泛音（基频、2、3、4.1 倍）与指数衰减，音色接近木质小钟 / 石磬，不偏电子也不偏金属。没有使用任何第三方采样，全部由 `scripts/build-reminder-sound.mjs` 生成。

## 声音参数

| 项目 | 值 |
| --- | --- |
| 总长 | 1.55 s |
| 采样 | 44.1 kHz · 16-bit · 单声道 |
| 峰值 | 0.620（−4.2 dBFS） |
| RMS | 0.145（−16.8 dBFS） |
| 综合响度 | −16.0 LUFS |
| 淡入 / 淡出 | 4 ms / 160 ms |
| 语音频段 | 主要能量在 140 Hz–1.4 kHz，不刺耳 |
| 文件 | WAV（PCM），136,754 字节 |

响度选择 −16 LUFS 而不是更响：提醒音要听得见，但不应盖过正在发生的事情，也不应在安静环境里吓人。它跟随系统音量、静音开关和勿扰模式。

## 三端播放

- **网页 / 桌面网页**：`src/reminder-sound.js` 的 `createReminderChime()` 用 `fetch` 读取同一份 WAV，经 Web Audio `decodeAudioData` 缓存后播放；浏览器要求用户手势，因此在第一次点击 / 触摸 / 按键时 `unlock()`，到点只调用 `play()`。Web Audio 不可用、解码失败或文件缺失时自动退回 `<audio>` 元素；两条路径都不会抛错打断提醒。
- **系统通知**：通知本身保持 `silent: true`，由上面的品牌音统一出声，避免系统提示音与「落印」叠在一起。系统通知的横幅 / 图标照常展示。
- **iOS**：`UNNotificationSound(named: "shiji-reminder.wav")`，文件在 `Shiji/` 资源目录内，随 Bundle 打包；前台展示也带同一声音。关闭「落印」开关时改用默认静音通知（不播放品牌音）。
- **Android**：独立通知渠道 `shiji_reminders_chime`，`setSound(android.resource://<package>/raw/shiji_reminder)`；静音渠道 `shiji_reminders` 不变。Android 的渠道声音在创建后不可更改，因此改声音时要同时换渠道 id，再按需删除旧渠道。
- **设置**：设置 → 提醒 → 「落印」提示音；关闭后提醒仍弹出，但不播放品牌音。可在设置里点「试听」；网页端试听也会解锁音频。
- **小程序 / 其他端**：目前没有提醒音，不在此规范内；接入时复用同一个 WAV 与「提醒时只响一次」的规则。

## 使用边界

- 只用于**提醒**：日程到点、稍后提醒再次到点、设置里的「试听」。不要用在保存成功、任务完成、按钮点击、错误提示或开屏上——这些已经有纸屑、印章或视觉反馈。
- 一次提醒只响一次；不要循环、叠加或加速。稍后提醒被视为一次新的到点，可以再响。
- 不自行升调 / 降调 / 裁剪 / 重新压缩成有损格式；要改就改生成脚本，再一起生成所有副本。
- 不改文件名：iOS 与 Android 资源都按 `shiji-reminder.wav` / `shiji_reminder` 引用，改名会让系统静默退回默认提示音。
- 不要把它当铃声、闹钟或品牌音乐使用；「落印」只有 1.55 秒，它是一枚印，不是一首歌。
- 声音只是提醒的补充，不替代系统通知、勿扰模式或静音开关；不要用「没听见」作为未提醒的理由。

## 文件与再生成

| 路径 | 用途 |
| --- | --- |
| `brand/sound/shiji-reminder.wav` | 声音母版 |
| `brand/sound/shiji-reminder-wave.svg` | 纸面用波形图（松墨绿） |
| `brand/sound/shiji-reminder-wave-light.svg` | 深绿试听卡用波形图（纸白） |
| `assets/sounds/shiji-reminder.wav` | 网页 / 桌面网页播放副本 |
| `mobile/ios/Shiji/shiji-reminder.wav` | iOS Bundle 副本 |
| `mobile/android/app/src/main/res/raw/shiji_reminder.wav` | Android raw 副本 |
| `brand/sound.html` | 可试听、可编辑的声音品牌卡（1600×960） |
| `docs/brand/sound-card.png` | 声音品牌卡渲染图（1600×960） |
| `scripts/build-reminder-sound.mjs` | 合成 WAV、同步三端副本并生成波形 SVG |
| `scripts/build-sound-card.mjs` | 用 Playwright 把 `brand/sound.html` 渲染成 PNG |

```bash
cd shiji-app

# 重新合成「落印」，同时更新三端副本与波形 SVG
npm run sound:build

# 重新生成声音品牌卡 PNG（需要 Playwright 与 Chromium）
PLAYWRIGHT_MODULE=/path/to/playwright npm run brand:sound
```

改声音时只改 `scripts/build-reminder-sound.mjs` 里的 `REMINDER_SOUND.events`、`REMINDER_SOUND.peak` 与 `REMINDER_SOUND.duration`，然后运行 `npm run sound:build`；不要手工编辑 WAV。改了时长后，记得同步 `brand/sound.html` 上的 `1.55 s` 与时间线文案，并重新生成声音卡。

代码入口：`scripts/build-reminder-sound.mjs`、`src/reminder-sound.js`、`src/app.js` 的 `playReminderChime()` / `unlockReminderAudio()` / `test-chime` 动作、`mobile/ios/Shiji/Reminders.swift`、`mobile/android/app/src/main/java/com/shiji/app/Reminders.kt`；`sw.js` 预缓存 WAV，`server.mjs` 与 `sync-server.mjs` 的 MIME 表已收录 `.wav`，macOS 打包白名单（`mac/scripts/prepare-renderer.mjs`）收录了 `assets/sounds/`。改路径时这几处与 `tests/brand.test.mjs` 要一起改。
