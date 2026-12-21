import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createSpeechController,
  getSpeechRecognitionClass,
  isSpeechSupported,
  speechErrorMessage,
} from '../src/speech.js';

class FakeRecognition {
  constructor() {
    FakeRecognition.instances.push(this);
    this.lang = '';
    this.continuous = false;
    this.interimResults = false;
    this.maxAlternatives = 0;
    this.startCalls = 0;
    this.stopCalls = 0;
  }

  start() {
    this.startCalls += 1;
    this.onstart?.();
  }

  stop() {
    this.stopCalls += 1;
    this.onend?.();
  }

  abort() {
    this.onend?.();
  }
}
FakeRecognition.instances = [];

test('speech support detection follows available constructors', () => {
  assert.equal(isSpeechSupported({}), false);
  assert.equal(isSpeechSupported({ webkitSpeechRecognition: FakeRecognition }), true);
  assert.equal(
    getSpeechRecognitionClass({ SpeechRecognition: FakeRecognition }) === FakeRecognition,
    true,
  );
});

test('speechErrorMessage maps known error codes', () => {
  assert.match(speechErrorMessage('not-allowed'), /麦克风/);
  assert.match(speechErrorMessage('no-speech'), /没有听到/);
  assert.match(speechErrorMessage('network'), /联网/);
  assert.match(speechErrorMessage('unsupported'), /不支持/);
  assert.match(speechErrorMessage('something-else'), /再试一次/);
});

test('createSpeechController reports interim and final results', () => {
  FakeRecognition.instances = [];
  const finals = [];
  const interims = [];
  const states = [];
  const errors = [];
  const controller = createSpeechController({
    scope: { webkitSpeechRecognition: FakeRecognition },
    onInterim: (text) => interims.push(text),
    onFinal: (text) => finals.push(text),
    onState: (active) => states.push(active),
    onError: (error) => errors.push(error),
  });

  assert.equal(controller.supported, true);
  assert.equal(controller.start(), true);
  assert.equal(controller.active, true);
  assert.equal(FakeRecognition.instances.length, 1);
  const recognition = FakeRecognition.instances[0];
  assert.equal(recognition.lang, 'zh-CN');
  assert.equal(recognition.continuous, true);

  recognition.onresult({
    resultIndex: 0,
    results: [
      Object.assign([{ transcript: '正在说' }], { isFinal: false }),
      Object.assign([{ transcript: ' 你好 ' }], { isFinal: true }),
    ],
  });
  assert.deepEqual(interims, ['正在说']);
  assert.deepEqual(finals, ['你好']);

  recognition.onerror({ error: 'no-speech' });
  assert.equal(errors.length, 1);
  assert.equal(errors[0].code, 'no-speech');

  controller.stop();
  assert.equal(recognition.stopCalls, 1);
  assert.equal(controller.active, false);
  assert.deepEqual(states, [true, false]);
});

test('createSpeechController handles unsupported browsers and aborts', () => {
  const errors = [];
  const unsupported = createSpeechController({
    scope: {},
    onError: (error) => errors.push(error),
  });
  assert.equal(unsupported.supported, false);
  assert.equal(unsupported.start(), false);
  assert.equal(errors[0].code, 'unsupported');

  FakeRecognition.instances = [];
  const states = [];
  const controller = createSpeechController({
    scope: { SpeechRecognition: FakeRecognition },
    onState: (active) => states.push(active),
  });
  controller.start();
  controller.abort();
  assert.equal(controller.active, false);
  assert.deepEqual(states, [true, false]);
});
