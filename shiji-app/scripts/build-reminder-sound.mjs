#!/usr/bin/env node
// 生成「时印 · 落印」品牌提醒音。
// 用法：node scripts/build-reminder-sound.mjs
// 输出：品牌母版、网页运行副本、iOS 资源、Android raw 资源（内容完全一致）。
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { REMINDER_SOUND } from '../src/reminder-sound.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SR = REMINDER_SOUND.sampleRate;
const N = Math.round(REMINDER_SOUND.duration * SR);
const TAU = Math.PI * 2;

const TARGETS = [
  'brand/sound/shiji-reminder.wav',
  'assets/sounds/shiji-reminder.wav',
  'mobile/ios/Shiji/shiji-reminder.wav',
  'mobile/android/app/src/main/res/raw/shiji_reminder.wav',
  'mobile/harmony/entry/src/main/resources/rawfile/shiji-reminder.wav',
];

function envelope(t, attack, tau) {
  if (t < 0) return 0;
  if (t < attack) return t / attack;
  return Math.exp(-(t - attack) / tau);
}

function render() {
  const mix = new Float64Array(N);

  // 印面落纸：D3 低频带下滑 + 轻微二次谐波，先让人“感觉到”再“听到”。
  const stamp = REMINDER_SOUND.events.find((event) => event.type === 'stamp');
  if (stamp) {
    for (let i = Math.max(0, Math.round(stamp.at * SR)); i < N; i += 1) {
      const t = i / SR - stamp.at;
      const env = envelope(t, 0.004, stamp.tau);
      if (env < 1e-5) continue;
      const phase =
        TAU * (stamp.freq * t + (stamp.fromFreq - stamp.freq) * stamp.glide * (1 - Math.exp(-t / stamp.glide)));
      const body = Math.sin(phase) + stamp.harmonic * Math.sin(2 * phase) * Math.exp(-t / 0.045);
      mix[i] += stamp.gain * env * body;
    }
  }

  // 纸质“嗒”声：确定性白噪声过带通，给印面一点干涩的纹理。
  const noise = REMINDER_SOUND.events.find((event) => event.type === 'noise');
  if (noise) {
    const w0 = (TAU * noise.center) / SR;
    const alpha = Math.sin(w0) / (2 * noise.q);
    const b0 = alpha;
    const b2 = -alpha;
    const a0 = 1 + alpha;
    const a1 = -2 * Math.cos(w0);
    const a2 = 1 - alpha;
    let state = 0x9e3779b9;
    let x1 = 0;
    let x2 = 0;
    let y1 = 0;
    let y2 = 0;
    const start = Math.max(0, Math.round(noise.at * SR));
    const length = Math.min(Math.round(noise.length * SR), N - start);
    for (let n = 0; n < length; n += 1) {
      state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
      const x0 = (state / 0xffffffff) * 2 - 1;
      const y0 = (b0 * x0 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
      x2 = x1;
      x1 = x0;
      y2 = y1;
      y1 = y0;
      const t = n / SR;
      mix[start + n] += noise.gain * y0 * envelope(t, 0.002, noise.tau);
    }
  }

  // 铃音：D–A–D 三个基频，各自叠加 2× / 3× / 4.1× 泛音，高泛音衰减更快。
  for (const event of REMINDER_SOUND.events) {
    if (event.type !== 'bell') continue;
    for (const partial of event.partials) {
      const frequency = event.freq * partial.ratio;
      const tau = event.tau * partial.tau;
      const start = Math.max(0, Math.round(event.at * SR));
      for (let i = start; i < N; i += 1) {
        const t = i / SR - event.at;
        const env = envelope(t, 0.005, tau);
        if (env < 1e-6) continue;
        mix[i] += event.gain * partial.gain * env * Math.sin(TAU * frequency * t);
      }
    }
  }

  // 首尾微淡入淡出，避免任何“咔哒”。
  const fadeIn = Math.round(0.004 * SR);
  const fadeOut = Math.round(0.16 * SR);
  for (let i = 0; i < fadeIn && i < N; i += 1) mix[i] *= Math.sin((Math.PI / 2) * (i / fadeIn));
  for (let i = 0; i < fadeOut && i < N; i += 1) {
    mix[N - 1 - i] *= Math.sin((Math.PI / 2) * (i / fadeOut));
  }

  let peak = 0;
  for (let i = 0; i < N; i += 1) peak = Math.max(peak, Math.abs(mix[i]));
  if (!Number.isFinite(peak) || peak === 0) throw new Error('silent render');
  const master = REMINDER_SOUND.peak / peak;
  for (let i = 0; i < N; i += 1) mix[i] *= master;

  let sumSquares = 0;
  let max = 0;
  for (let i = 0; i < N; i += 1) {
    sumSquares += mix[i] * mix[i];
    max = Math.max(max, Math.abs(mix[i]));
  }
  return { samples: mix, peak: max, rms: Math.sqrt(sumSquares / N), rawPeak: peak, master };
}

function wavBytes(samples) {
  const dataSize = samples.length * 2;
  const bytes = Buffer.alloc(44 + dataSize);
  bytes.write('RIFF', 0, 'ascii');
  bytes.writeUInt32LE(36 + dataSize, 4);
  bytes.write('WAVE', 8, 'ascii');
  bytes.write('fmt ', 12, 'ascii');
  bytes.writeUInt32LE(16, 16);
  bytes.writeUInt16LE(1, 20); // PCM
  bytes.writeUInt16LE(1, 22); // mono
  bytes.writeUInt32LE(SR, 24);
  bytes.writeUInt32LE(SR * 2, 28);
  bytes.writeUInt16LE(2, 32);
  bytes.writeUInt16LE(16, 34);
  bytes.write('data', 36, 'ascii');
  bytes.writeUInt32LE(dataSize, 40);
  for (let i = 0; i < samples.length; i += 1) {
    const value = Math.max(-1, Math.min(1, samples[i]));
    bytes.writeInt16LE(Math.round(value * 32767), 44 + i * 2);
  }
  return bytes;
}

// 与声音同源的波形图：声音母版一变，波形与品牌卡也不会停留在旧版本。
function waveSvg(samples, peak, ink = '#1D5648') {
  const bins = 180;
  const left = 10;
  const span = 900;
  const center = 90;
  const maxHeight = 132;
  const bars = [];
  for (let bin = 0; bin < bins; bin += 1) {
    const from = Math.floor((bin / bins) * samples.length);
    const to = Math.floor(((bin + 1) / bins) * samples.length);
    let top = 0;
    for (let i = from; i < to; i += 1) top = Math.max(top, Math.abs(samples[i]));
    const height = Math.max(1.6, (top / peak) * maxHeight);
    const x = left + bin * (span / bins);
    bars.push(
      `<rect x="${x.toFixed(2)}" y="${(center - height / 2).toFixed(2)}" width="3.2" height="${height.toFixed(
        2,
      )}" rx="1.6"/>`,
    );
  }
  const dotX = left + (0.49 / REMINDER_SOUND.duration) * span;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 180" role="img" aria-label="「落印」波形，朱砂线标出 0.49 秒的落点">
  <defs>
    <linearGradient id="wave" x1="0" y1="0" x2="920" y2="0" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="${ink}"/>
      <stop offset="0.56" stop-color="${ink}"/>
      <stop offset="1" stop-color="${ink}" stop-opacity="0.22"/>
    </linearGradient>
  </defs>
  <g fill="url(#wave)">${bars.join('')}</g>
  <line x1="${dotX.toFixed(1)}" x2="${dotX.toFixed(1)}" y1="16" y2="168" stroke="#E26043" stroke-width="1.4" opacity="0.85"/>
  <circle cx="${dotX.toFixed(1)}" cy="14" r="3.6" fill="#E26043"/>
</svg>
`;
}

const { samples, peak, rms, rawPeak } = render();
const bytes = wavBytes(samples);
const sha = createHash('sha256').update(bytes).digest('hex').slice(0, 16);
for (const target of TARGETS) {
  const full = path.join(ROOT, target);
  mkdirSync(path.dirname(full), { recursive: true });
  writeFileSync(full, bytes);
}
mkdirSync(path.join(ROOT, 'brand/sound'), { recursive: true });
writeFileSync(path.join(ROOT, 'brand/sound/shiji-reminder-wave.svg'), waveSvg(samples, peak));
writeFileSync(path.join(ROOT, 'brand/sound/shiji-reminder-wave-light.svg'), waveSvg(samples, peak, '#FDFBF7'));
const db = (value) => (20 * Math.log10(value)).toFixed(1);
console.log('「时印 · 落印」提醒音已生成');
console.log(`  ${REMINDER_SOUND.duration.toFixed(2)}s · ${SR}Hz · 16-bit mono · ${bytes.length} bytes`);
console.log(`  peak ${peak.toFixed(3)} (${db(peak)} dBFS) · rms ${rms.toFixed(3)} (${db(rms)} dBFS) · raw peak ${rawPeak.toFixed(3)}`);
console.log(`  sha256 ${sha}…`);
for (const target of TARGETS) console.log(`  → ${target}`);
console.log('  → brand/sound/shiji-reminder-wave.svg');
console.log('  → brand/sound/shiji-reminder-wave-light.svg');
