import test from 'node:test';
import assert from 'node:assert/strict';
import {
  NOTE_ATTACHMENT_MAX,
  NOTE_ATTACHMENT_MAX_BYTES,
  TRANSACTION_ATTACHMENT_MAX,
  attachmentKind,
  blobToDataUrl,
  dataUrlToBlob,
  fileSizeLabel,
  validateAttachmentFile,
} from '../src/attachments.js';

test('attachmentKind splits images from other files', () => {
  assert.equal(attachmentKind('image/png'), 'image');
  assert.equal(attachmentKind('IMAGE/JPEG'), 'image');
  assert.equal(attachmentKind('application/pdf'), 'file');
  assert.equal(attachmentKind(undefined), 'file');
});

test('fileSizeLabel formats bytes, KB and MB', () => {
  assert.equal(fileSizeLabel(0), '0 B');
  assert.equal(fileSizeLabel(512), '512 B');
  assert.equal(fileSizeLabel(2048), '2.0 KB');
  assert.equal(fileSizeLabel(20 * 1024), '20 KB');
  assert.equal(fileSizeLabel(3 * 1024 * 1024), '3.0 MB');
});

test('validateAttachmentFile accepts valid files and derives metadata', () => {
  const result = validateAttachmentFile({ name: '照片.png', type: 'image/png', size: 2048 });
  assert.equal(result.ok, true);
  assert.equal(result.attachment.name, '照片.png');
  assert.equal(result.attachment.kind, 'image');
  assert.equal(result.attachment.size, 2048);
  assert.match(result.attachment.id, /^f/);
});

test('validateAttachmentFile enforces count, size and non-empty files', () => {
  const filled = validateAttachmentFile(
    { name: 'a.pdf', type: 'application/pdf', size: 10 },
    { existingCount: NOTE_ATTACHMENT_MAX },
  );
  assert.equal(filled.ok, false);
  assert.match(filled.error, /最多保存/);

  const huge = validateAttachmentFile(
    { name: 'big.zip', size: NOTE_ATTACHMENT_MAX_BYTES + 1 },
    { maxBytes: NOTE_ATTACHMENT_MAX_BYTES },
  );
  assert.equal(huge.ok, false);
  assert.match(huge.error, /超过/);

  const empty = validateAttachmentFile({ name: 'empty.txt', size: 0 });
  assert.equal(empty.ok, false);
  assert.match(empty.error, /空文件/);

  assert.equal(validateAttachmentFile(null).ok, false);
});

test('validateAttachmentFile supports transaction wording', () => {
  const full = validateAttachmentFile(
    { name: '发票.pdf', type: 'application/pdf', size: 10 },
    { existingCount: TRANSACTION_ATTACHMENT_MAX, maxCount: TRANSACTION_ATTACHMENT_MAX, label: '笔账目' },
  );
  assert.equal(full.ok, false);
  assert.equal(full.error, `每笔账目最多保存 ${TRANSACTION_ATTACHMENT_MAX} 个附件。`);
});

test('dataUrlToBlob and blobToDataUrl round-trip', async () => {
  const source = 'data:text/plain;base64,5L2g5aW9';
  const blob = dataUrlToBlob(source);
  assert.equal(blob.type, 'text/plain');
  assert.equal(await blob.text(), '你好');
  const encoded = await blobToDataUrl(blob);
  assert.equal(encoded, source);

  const plain = dataUrlToBlob('data:text/plain,hello%20world');
  assert.equal(await plain.text(), 'hello world');

  assert.throws(() => dataUrlToBlob('not-a-data-url'), /格式无效/);
  assert.throws(() => dataUrlToBlob('data:text/plain;base64,@@@'), /base64/);
  await assert.rejects(blobToDataUrl(null), /为空/);
});
