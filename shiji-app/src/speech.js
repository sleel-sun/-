/**
 * 语音输入：封装浏览器 SpeechRecognition（Web Speech API）。
 * 支持注入 scope（globalThis / 测试替身），识别结果通过 onInterim / onFinal 返回。
 */

export function getSpeechRecognitionClass(scope = globalThis) {
  return scope?.SpeechRecognition || scope?.webkitSpeechRecognition || null;
}

export function isSpeechSupported(scope = globalThis) {
  return Boolean(getSpeechRecognitionClass(scope));
}

export function speechErrorMessage(code) {
  switch (code) {
    case 'not-allowed':
    case 'service-not-allowed':
      return '没有麦克风权限，请在浏览器地址栏允许使用麦克风后再试。';
    case 'audio-capture':
      return '没有检测到可用的麦克风。';
    case 'no-speech':
      return '没有听到声音，请靠近麦克风再试一次。';
    case 'network':
      return '语音识别需要联网，当前网络不可用。';
    case 'language-not-supported':
      return '当前浏览器不支持中文语音识别。';
    case 'unsupported':
      return '当前浏览器不支持语音输入，可以换用 Chrome 或 Edge 试试。';
    default:
      return '语音输入中断了，请再试一次。';
  }
}

/**
 * 创建一个可重复 start / stop 的语音识别控制器。
 * onState(active) 表示识别是否在进行；onError({ code, message }) 报告问题。
 */
export function createSpeechController({
  scope = globalThis,
  lang = 'zh-CN',
  onInterim,
  onFinal,
  onState,
  onError,
} = {}) {
  const Recognition = getSpeechRecognitionClass(scope);
  let recognition = null;
  let active = false;
  let startedAt = 0;

  const setActive = (value) => {
    if (active === value) return;
    active = value;
    if (typeof onState === 'function') onState(active);
  };

  const detach = () => {
    if (!recognition) return;
    recognition.onresult = null;
    recognition.onerror = null;
    recognition.onend = null;
    recognition.onstart = null;
    recognition = null;
  };

  const controller = {
    supported: Boolean(Recognition),
    get active() {
      return active;
    },
    start() {
      if (!Recognition) {
        if (typeof onError === 'function') {
          onError({ code: 'unsupported', message: speechErrorMessage('unsupported') });
        }
        return false;
      }
      if (active) return true;
      try {
        recognition = new Recognition();
        recognition.lang = lang;
        recognition.continuous = true;
        recognition.interimResults = true;
        recognition.maxAlternatives = 1;
      } catch {
        detach();
        if (typeof onError === 'function') {
          onError({ code: 'unsupported', message: speechErrorMessage('unsupported') });
        }
        return false;
      }
      recognition.onstart = () => {
        startedAt = Date.now();
        setActive(true);
      };
      recognition.onresult = (event) => {
        let interim = '';
        const results = event?.results || [];
        for (let index = event?.resultIndex ?? 0; index < results.length; index += 1) {
          const result = results[index];
          const text = String(result?.[0]?.transcript ?? '');
          if (!text) continue;
          if (result.isFinal) {
            if (typeof onFinal === 'function') onFinal(text.trim());
          } else {
            interim += text;
          }
        }
        if (typeof onInterim === 'function') onInterim(interim.trim());
      };
      recognition.onerror = (event) => {
        const code = String(event?.error || 'unknown');
        if (code === 'aborted') return;
        if (typeof onError === 'function') onError({ code, message: speechErrorMessage(code) });
      };
      recognition.onend = () => {
        detach();
        setActive(false);
      };
      try {
        recognition.start();
      } catch {
        detach();
        if (typeof onError === 'function') {
          onError({ code: 'start-failed', message: speechErrorMessage('start-failed') });
        }
        return false;
      }
      startedAt = Date.now();
      // 某些实现不会触发 onstart，直接标记为活动中。
      setActive(true);
      return true;
    },
    stop() {
      if (!recognition) {
        setActive(false);
        return;
      }
      try {
        recognition.stop();
      } catch {
        // ignore
      }
    },
    abort() {
      if (recognition) {
        try {
          recognition.abort();
        } catch {
          // ignore
        }
      }
      detach();
      setActive(false);
    },
    get startedAt() {
      return startedAt;
    },
  };
  return controller;
}
