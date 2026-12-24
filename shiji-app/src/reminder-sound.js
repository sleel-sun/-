// 品牌提醒音「时印 · 落印」—— 设计规范与运行时播放器。
//
// 声音是视觉标识的听觉对应物：
//   0.00s  印面落纸的闷响（D3 低频 + 一小段纸质噪声）
//   0.10s  「时」：D5，五度上行第一步
//   0.29s  「迹」：A5，五度落定
//   0.49s  「点」：D6 高八度 + 一枚极轻的 D7 余辉，对应方印右下角的朱砂点
//
// 三个音构成 D–A–D 的开放五度：上行、解决、没有三度音的情绪偏向；
// 全部为加法合成（基频 + 2× / 3× / 4.1× 泛音），尾音 1.55 秒内收束。
// 母版由 scripts/build-reminder-sound.mjs 按同一份 events 渲染为 16-bit / 44.1kHz 单声道 WAV。

const BELL_PARTIALS = [
  { ratio: 1, gain: 1, tau: 1 },
  { ratio: 2, gain: 0.3, tau: 0.56 },
  { ratio: 3, gain: 0.12, tau: 0.34 },
  { ratio: 4.1, gain: 0.055, tau: 0.22 },
];

export const REMINDER_SOUND = Object.freeze({
  id: 'shiji-seal',
  name: '落印',
  file: './assets/sounds/shiji-reminder.wav',
  duration: 1.55,
  sampleRate: 44100,
  peak: 0.62,
  motif: [587.33, 880, 1174.66],
  events: [
    { type: 'stamp', at: 0, freq: 146.83, fromFreq: 196, glide: 0.07, gain: 0.3, tau: 0.09, harmonic: 0.22 },
    { type: 'noise', at: 0, gain: 0.055, center: 920, q: 0.9, tau: 0.032, length: 0.18 },
    { type: 'bell', at: 0.095, freq: 587.33, gain: 0.19, tau: 0.3, partials: BELL_PARTIALS },
    { type: 'bell', at: 0.285, freq: 880, gain: 0.17, tau: 0.38, partials: BELL_PARTIALS },
    { type: 'bell', at: 0.49, freq: 1174.66, gain: 0.11, tau: 0.34, partials: BELL_PARTIALS },
    { type: 'bell', at: 0.515, freq: 2349.32, gain: 0.018, tau: 0.09, partials: [{ ratio: 1, gain: 1, tau: 1 }] },
  ],
});

// 播放器：以 WAV 为唯一声音源，Web Audio 负责精确无延迟播放；
// 环境没有 AudioContext 或解码失败时退回 <audio>。首次手势时 unlock() 预热。
export function createReminderChime({
  AudioCtor = globalThis.AudioContext || globalThis.webkitAudioContext,
  fetchImpl = globalThis.fetch ? globalThis.fetch.bind(globalThis) : null,
  audioFactory = typeof globalThis.Audio === 'function' ? (url) => new globalThis.Audio(url) : null,
} = {}) {
  let ctx = null;
  let buffer = null;
  let loading = null;
  let active = null;

  function resolveUrl() {
    const base = globalThis.document?.baseURI || globalThis.location?.href;
    if (!base) throw new Error('no document base URL');
    return new URL(REMINDER_SOUND.file, base).href;
  }

  function ensureContext() {
    if (ctx || !AudioCtor) return ctx;
    try {
      ctx = new AudioCtor();
    } catch {
      ctx = null;
    }
    return ctx;
  }

  async function load() {
    if (buffer) return buffer;
    if (loading) return loading;
    loading = (async () => {
      const c = ensureContext();
      if (!c || !fetchImpl) throw new Error('audio unavailable');
      const response = await fetchImpl(resolveUrl());
      if (!response.ok) throw new Error(`chime fetch ${response.status}`);
      const data = await response.arrayBuffer();
      const decoded = await new Promise((resolve, reject) => {
        let settled = false;
        const ok = (value) => {
          if (settled) return;
          settled = true;
          resolve(value);
        };
        const fail = (error) => {
          if (settled) return;
          settled = true;
          reject(error);
        };
        try {
          const maybe = c.decodeAudioData(data, ok, fail);
          if (maybe && typeof maybe.then === 'function') maybe.then(ok, fail);
        } catch (error) {
          fail(error);
        }
      });
      buffer = decoded;
      return decoded;
    })().finally(() => {
      loading = null;
    });
    return loading;
  }

  function unlock() {
    try {
      const c = ensureContext();
      if (c?.state === 'suspended') c.resume().catch(() => {});
      load().catch(() => {});
    } catch {
      // 声音是可选增强；失败不影响提醒流程。
    }
  }

  async function playFallback() {
    if (!audioFactory) return false;
    try {
      const audio = audioFactory(resolveUrl());
      audio.volume = 1;
      await audio.play();
      active = audio;
      return true;
    } catch {
      return false;
    }
  }

  async function play() {
    try {
      const c = ensureContext();
      if (!c) return playFallback();
      const buf = buffer || (await load());
      if (!buf) return playFallback();
      if (c.state === 'suspended') {
        try {
          await c.resume();
        } catch {
          // 仍可尝试走 <audio>。
        }
      }
      const source = c.createBufferSource();
      source.buffer = buf;
      const gain = c.createGain();
      gain.gain.value = 1;
      source.connect(gain).connect(c.destination);
      source.start(c.currentTime + 0.02);
      active = source;
      return true;
    } catch {
      return playFallback();
    }
  }

  function stop() {
    try {
      active?.stop?.();
      active?.pause?.();
    } catch {
      // ignore
    }
    active = null;
  }

  return {
    unlock,
    play,
    stop,
    preload: () => load().catch(() => {}),
    get ready() {
      return Boolean(buffer);
    },
  };
}
