import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile, stat } from 'node:fs/promises';
import { REMINDER_SOUND, createReminderChime } from '../src/reminder-sound.js';

const readText = (path) => readFile(new URL(`../${path}`, import.meta.url), 'utf8');
const readBuf = (path) => readFile(new URL(`../${path}`, import.meta.url));
const exists = async (path) => {
  try {
    await stat(new URL(`../${path}`, import.meta.url));
    return true;
  } catch {
    return false;
  }
};
const sha = (buffer) => createHash('sha256').update(buffer).digest('hex');

const SOUND_FILE = 'assets/sounds/shiji-reminder.wav';
const COPIES = [
  'brand/sound/shiji-reminder.wav',
  SOUND_FILE,
  'mobile/ios/Shiji/shiji-reminder.wav',
  'mobile/android/app/src/main/res/raw/shiji_reminder.wav',
  'mobile/harmony/entry/src/main/resources/rawfile/shiji-reminder.wav',
];

function readWav(buffer) {
  assert.equal(buffer.toString('ascii', 0, 4), 'RIFF');
  assert.equal(buffer.toString('ascii', 8, 12), 'WAVE');
  assert.equal(buffer.readUInt16LE(20), 1, 'PCM');
  const channels = buffer.readUInt16LE(22);
  const sampleRate = buffer.readUInt32LE(24);
  const bits = buffer.readUInt16LE(34);
  const dataBytes = buffer.readUInt32LE(40);
  assert.equal(buffer.length, 44 + dataBytes);
  const count = dataBytes / 2;
  const samples = new Float64Array(count);
  for (let i = 0; i < count; i += 1) samples[i] = buffer.readInt16LE(44 + i * 2) / 32768;
  return { channels, sampleRate, bits, samples, duration: count / sampleRate };
}

// Goertzel：直接量一个窗口里某个音高的能量；纯合成音让“三枚音是否落在该落的位置”可被回归。
function toneEnergy(samples, rate, start, length, freq) {
  const from = Math.round(start * rate);
  const count = Math.round(length * rate);
  const k = 2 * Math.cos((2 * Math.PI * freq) / rate);
  let q0 = 0;
  let q1 = 0;
  let q2 = 0;
  for (let i = 0; i < count; i += 1) {
    const window = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / (count - 1));
    q0 = k * q1 - q2 + (samples[from + i] ?? 0) * window;
    q2 = q1;
    q1 = q0;
  }
  return Math.sqrt(Math.max(0, q1 * q1 + q2 * q2 - k * q1 * q2)) / count;
}

function rms(samples, rate, start, end) {
  const from = Math.round(start * rate);
  const to = Math.min(samples.length, Math.round(end * rate));
  let sum = 0;
  for (let i = from; i < to; i += 1) sum += samples[i] * samples[i];
  return Math.sqrt(sum / Math.max(1, to - from));
}

test('reminder chime spec is 落印: D–A–D open fifth, three rises then the cinnabar dot', () => {
  assert.equal(REMINDER_SOUND.id, 'shiji-seal');
  assert.equal(REMINDER_SOUND.name, '落印');
  assert.equal(REMINDER_SOUND.file, './assets/sounds/shiji-reminder.wav');
  assert.equal(REMINDER_SOUND.duration, 1.55);
  assert.equal(REMINDER_SOUND.sampleRate, 44100);
  assert.equal(REMINDER_SOUND.peak, 0.62);
  assert.deepEqual(REMINDER_SOUND.motif, [587.33, 880, 1174.66]);
  // 纯五度 880/587.33 ≈ 1.5；末音高八度 1174.66/587.33 ≈ 2——没有三度，不站大小调。
  assert.ok(Math.abs(REMINDER_SOUND.motif[1] / REMINDER_SOUND.motif[0] - 1.5) < 0.01);
  assert.ok(Math.abs(REMINDER_SOUND.motif[2] / REMINDER_SOUND.motif[0] - 2) < 0.001);

  const bells = REMINDER_SOUND.events.filter((event) => event.type === 'bell' && REMINDER_SOUND.motif.includes(event.freq));
  assert.deepEqual(bells.map((event) => event.freq), REMINDER_SOUND.motif);
  const times = REMINDER_SOUND.events.filter((event) => event.type === 'bell').map((event) => event.at);
  for (let i = 1; i < times.length; i += 1) assert.ok(times[i] > times[i - 1], 'bell events must be ordered');
  assert.equal(REMINDER_SOUND.events[0].type, 'stamp');
  assert.equal(REMINDER_SOUND.events[0].at, 0);
  assert.equal(REMINDER_SOUND.events.at(-1).freq, 2349.32, 'D7 shimmer closes the dot');
});

test('WAV master is 1.55s / 44.1kHz / 16-bit mono and every platform copy is byte-identical', async () => {
  const buffers = [];
  for (const file of COPIES) {
    assert.ok(await exists(file), `missing ${file}`);
    buffers.push(await readBuf(file));
  }
  const master = buffers[0];
  for (let i = 1; i < buffers.length; i += 1) {
    assert.equal(sha(buffers[i]), sha(master), `${COPIES[i]} must match the master`);
  }
  const wav = readWav(master);
  assert.equal(wav.channels, 1);
  assert.equal(wav.sampleRate, 44100);
  assert.equal(wav.bits, 16);
  assert.ok(Math.abs(wav.duration - 1.55) < 0.001);
  assert.equal(master.length, 136754);

  let peak = 0;
  let sum = 0;
  let clipped = 0;
  for (const sample of wav.samples) {
    const abs = Math.abs(sample);
    if (abs > peak) peak = abs;
    if (abs >= 0.999) clipped += 1;
    sum += sample * sample;
  }
  assert.equal(clipped, 0, 'no clipped samples');
  assert.ok(Math.abs(peak - 0.62) < 0.002, `peak ${peak} should sit at 0.62`);
  const overall = Math.sqrt(sum / wav.samples.length);
  assert.ok(overall > 0.13 && overall < 0.16, `RMS ${overall} should sit near −16 LUFS`);
  // 首尾必须收在静音附近：开头 4ms 淡入，结尾 160ms 淡出。
  assert.ok(rms(wav.samples, 44100, 0, 0.0005) < 0.008);
  assert.ok(rms(wav.samples, 44100, 1.53, 1.55) < 0.002);
  assert.ok(rms(wav.samples, 44100, 1.35, 1.55) < 0.02);
});

test('the three tones land in order: D5 then A5 then D6/D7, with a D3 stamp at the start', async () => {
  const wav = readWav(await readBuf(SOUND_FILE));
  const e = (start, length, freq) => toneEnergy(wav.samples, wav.sampleRate, start, length, freq);

  // 0.00 印面：D3 及其滑音起点附近有低频能量，高频背景很轻。
  const stamp = e(0.02, 0.06, 146.83) + e(0.02, 0.06, 196);
  assert.ok(stamp > 10 * e(0.02, 0.06, 300), 'stamp is a low-frequency thump');
  assert.ok(rms(wav.samples, wav.sampleRate, 0, 0.08) > 0.1);

  // 0.10 时：D5 比旁边 700Hz 高两个数量级；在它出现前，587Hz 几乎不存在。
  assert.ok(e(0.11, 0.13, 587.33) > 100 * e(0.11, 0.13, 700));
  assert.ok(e(0.11, 0.13, 587.33) > 10 * e(0.0, 0.08, 587.33));

  // 0.29 迹：A5 成为主音，且已经强过仍在衰减的 D5。
  assert.ok(e(0.3, 0.14, 880) > 100 * e(0.3, 0.14, 650));
  assert.ok(e(0.3, 0.14, 880) > 1.4 * e(0.3, 0.14, 587.33));

  // 0.49 点：D6 与 D7 余辉同时在场；A5 退到后面。
  assert.ok(e(0.52, 0.13, 1174.66) > 100 * e(0.52, 0.13, 1000));
  assert.ok(e(0.52, 0.13, 2349.32) > 100 * e(0.52, 0.13, 2100));
  // D5 的第 2 泛音也恰好落在 D6 上，所以用“落点前 vs 落点后”的跳升来确认新音出现。
  assert.ok(e(0.52, 0.13, 1174.66) > 3 * e(0.42, 0.06, 1174.66), 'D6 jumps in at the dot');
  assert.ok(e(0.52, 0.13, 2349.32) > 4 * e(0.42, 0.06, 2349.32), 'D7 shimmer joins at the dot');

  // 尾部：0.8s 之后只剩余音，1.4s 后已接近静音。
  assert.ok(rms(wav.samples, wav.sampleRate, 0.8, 1.0) < 0.09);
  assert.ok(rms(wav.samples, wav.sampleRate, 1.4, 1.55) < 0.015);
});

test('createReminderChime unlocks on a gesture, fetches once, and starts the decoded buffer', async () => {
  const originalDocument = globalThis.document;
  globalThis.document = { baseURI: 'https://shiji.test/app/' };
  try {
    const calls = [];
    let fetchedUrl = '';
    class FakeAudioContext {
      state = 'suspended';
      currentTime = 0;
      destination = {};
      resume() {
        this.state = 'running';
        calls.push('resume');
        return Promise.resolve();
      }
      async decodeAudioData() {
        calls.push('decode');
        return { duration: 1.55 };
      }
      createBufferSource() {
        return {
          buffer: null,
          connect(node) {
            return node;
          },
          start(at) {
            calls.push(`start:${at}`);
          },
        };
      }
      createGain() {
        return {
          gain: { value: 0 },
          connect(node) {
            return node;
          },
        };
      }
    }
    const fetchImpl = async (url) => {
      fetchedUrl = url;
      return { ok: true, status: 200, arrayBuffer: async () => new ArrayBuffer(16) };
    };
    let fallbackUsed = 0;
    const chime = createReminderChime({
      AudioCtor: FakeAudioContext,
      fetchImpl,
      audioFactory: () => {
        fallbackUsed += 1;
        return { volume: 0, play: async () => {} };
      },
    });
    chime.unlock();
    assert.equal(await chime.play(), true);
    assert.equal(fetchedUrl, 'https://shiji.test/app/assets/sounds/shiji-reminder.wav');
    assert.equal(fallbackUsed, 0);
    assert.equal(calls.filter((call) => call === 'decode').length, 1);
    assert.equal(calls.filter((call) => call.startsWith('start:')).length, 1);
    assert.equal(chime.ready, true);

    assert.equal(await chime.play(), true);
    assert.equal(calls.filter((call) => call === 'decode').length, 1, 'decoded buffer is cached');
    assert.equal(calls.filter((call) => call.startsWith('start:')).length, 2);
    chime.stop();
  } finally {
    globalThis.document = originalDocument;
  }
});

test('createReminderChime falls back to <audio> when Web Audio or the fetch fails', async () => {
  const originalDocument = globalThis.document;
  globalThis.document = { baseURI: 'https://shiji.test/app/' };
  try {
    const played = [];
    const audioFactory = (url) => {
      played.push(url);
      return { volume: 0, play: async () => {} };
    };
    const noWebAudio = createReminderChime({ AudioCtor: null, fetchImpl: async () => { throw new Error('must not fetch'); }, audioFactory });
    assert.equal(await noWebAudio.play(), true);
    assert.match(played[0], /\/assets\/sounds\/shiji-reminder\.wav$/);
    assert.equal(noWebAudio.ready, false);

    played.length = 0;
    const brokenFetch = createReminderChime({
      AudioCtor: class {
        state = 'running';
        resume() { return Promise.resolve(); }
        async decodeAudioData() { throw new Error('not reached'); }
      },
      fetchImpl: async () => ({ ok: false, status: 404 }),
      audioFactory,
    });
    assert.equal(await brokenFetch.play(), true, 'fallback must swallow the fetch failure');
    assert.equal(played.length, 1);

    played.length = 0;
    const decodeFails = createReminderChime({
      AudioCtor: class {
        state = 'running';
        resume() { return Promise.resolve(); }
        async decodeAudioData() { throw new Error('bad wav'); }
      },
      fetchImpl: async () => ({ ok: true, status: 200, arrayBuffer: async () => new ArrayBuffer(8) }),
      audioFactory,
    });
    assert.equal(await decodeFails.play(), true);
    assert.equal(played.length, 1);
  } finally {
    globalThis.document = originalDocument;
  }
});

test('web wiring uses the shared sound and system notifications stay silent', async () => {
  const app = await readText('src/app.js');
  assert.match(app, /import \{ createReminderChime \} from '\.\/reminder-sound\.js';/);
  assert.match(app, /function ensureReminderChime\(\)/);
  assert.match(app, /playReminderChime\(true\)/);
  assert.match(app, /data-action="test-chime"/);
  assert.match(app, /silent: true/);
  assert.match(app, /落印/);
  const sw = await readText('sw.js');
  assert.match(sw, /shiji-shell-v\d+/);
  assert.match(sw, /\.\/assets\/sounds\/shiji-reminder\.wav/);
  assert.match(sw, /\.\/src\/reminder-sound\.js/);
  assert.match(await readText('server.mjs'), /'\.wav': 'audio\/wav'/);
  const sync = await readText('sync-server.mjs');
  assert.match(sync, /'\/assets\/sounds\/shiji-reminder\.wav', 'assets\/sounds\/shiji-reminder\.wav'/);
  assert.match(sync, /'\.wav': 'audio\/wav'/);
  const pkg = JSON.parse(await readText('package.json'));
  assert.equal(pkg.scripts['sound:build'], 'node scripts/build-reminder-sound.mjs');
  assert.equal(pkg.scripts['brand:sound'], 'node scripts/build-sound-card.mjs');
});

test('iOS, Android and the macOS renderer all ship the same 落印 file', async () => {
  const ios = await readText('mobile/ios/Shiji/Reminders.swift');
  assert.match(ios, /UNNotificationSound\(named: UNNotificationSoundName\("shiji-reminder\.wav"\)\)/);
  const iosSettings = await readText('mobile/ios/Shiji/SettingsView.swift');
  assert.match(iosSettings, /落印/);
  const android = await readText('mobile/android/app/src/main/java/com/shiji/app/Reminders.kt');
  assert.match(android, /CHANNEL_SOUND = "shiji_reminders_chime"/);
  assert.match(android, /R\.raw\.shiji_reminder/);
  const androidSettings = await readText('mobile/android/app/src/main/java/com/shiji/app/ui/SettingsScreen.kt');
  assert.match(androidSettings, /落印/);
  const prepare = await readText('mac/scripts/prepare-renderer.mjs');
  assert.match(prepare, /'assets'/);
  assert.ok(await exists('brand/sound/README.md'));
  assert.ok(await exists('docs/brand/sound-card.png'));
});

test('sound card, waveform and docs stay in sync with the master', async () => {
  const html = await readText('brand/sound.html');
  assert.ok(!html.includes('__SHIJI_SERIF__'), 'the embedded serif subset must be inlined');
  assert.match(html, /@font-face/);
  assert.match(html, /data:font\/woff2;base64,/);
  assert.match(html, /<audio id="preview" src="\.\.\/assets\/sounds\/shiji-reminder\.wav"/);
  assert.match(html, /sound\/shiji-reminder-wave-light\.svg/);
  assert.match(html, /落印/);
  assert.match(html, /0\.49 s/);
  const png = await readBuf('docs/brand/sound-card.png');
  assert.equal(png.readUInt32BE(16), 1600);
  assert.equal(png.readUInt32BE(20), 960);

  const wave = await readText('brand/sound/shiji-reminder-wave-light.svg');
  assert.match(wave, /viewBox="0 0 920 180"/);
  assert.equal((wave.match(/<rect /g) || []).length, 180);
  assert.match(wave, /stroke="#E26043"/);
  assert.ok((await readText('brand/sound/shiji-reminder-wave.svg')).includes('<stop offset="0" stop-color="#1D5648"/>'));
  const soundDoc = await readText('brand/sound/README.md');
  assert.match(soundDoc, /−16\.0 LUFS/);
  assert.match(soundDoc, /1\.55 s/);
  const brandDoc = await readText('brand/README.md');
  assert.match(brandDoc, /声音 · 落印/);
  assert.match(brandDoc, /brand\/sound\/README\.md/);
});
