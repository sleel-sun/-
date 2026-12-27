/**
 * 附件：文件校验、IndexedDB blob 存取与 dataURL 转换（用于备份导入导出）。
 * 笔记与账目共用同一套附件存储，按归属对象分别限制数量。
 */

export const NOTE_ATTACHMENT_MAX = 8;
export const NOTE_ATTACHMENT_MAX_BYTES = 10 * 1024 * 1024;
export const TRANSACTION_ATTACHMENT_MAX = 8;
export const TRANSACTION_ATTACHMENT_MAX_BYTES = NOTE_ATTACHMENT_MAX_BYTES;
export const ATTACHMENT_DB_NAME = 'shiji-files';
export const ATTACHMENT_DB_VERSION = 1;
export const ATTACHMENT_STORE = 'files';

export const ATTACHMENT_ACCEPT =
  'image/*,.pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.txt,.md,.markdown,.csv,.json,.rtf';

export function attachmentKind(type) {
  return /^image\//i.test(String(type ?? '')) ? 'image' : 'file';
}

export function fileSizeLabel(bytes) {
  const value = Number(bytes);
  if (!Number.isFinite(value) || value <= 0) return '0 B';
  if (value < 1024) return `${Math.round(value)} B`;
  if (value < 1024 * 1024) return `${(value / 1024).toFixed(value < 10 * 1024 ? 1 : 0)} KB`;
  return `${(value / (1024 * 1024)).toFixed(1)} MB`;
}

/**
 * 校验待上传文件，返回可直接写入笔记或账目的元数据（id / createdAt 由调用方补齐或采用默认）。
 */
export function validateAttachmentFile(
  file,
  {
    existingCount = 0,
    maxCount = NOTE_ATTACHMENT_MAX,
    maxBytes = NOTE_ATTACHMENT_MAX_BYTES,
    label = '篇笔记',
  } = {},
) {
  if (!file) return { ok: false, error: '没有选择文件。' };
  const name = String(file.name ?? '').trim().slice(0, 120) || '未命名文件';
  if (existingCount >= maxCount) {
    return { ok: false, error: `每${label}最多保存 ${maxCount} 个附件。` };
  }
  const size = Number(file.size ?? 0);
  if (!Number.isFinite(size) || size <= 0) {
    return { ok: false, error: `「${name}」是空文件，无法添加。` };
  }
  if (size > maxBytes) {
    return { ok: false, error: `「${name}」超过 ${fileSizeLabel(maxBytes)}，请压缩后再添加。` };
  }
  const type = String(file.type ?? '').trim().slice(0, 100) || 'application/octet-stream';
  const kind = attachmentKind(type);
  return {
    ok: true,
    attachment: {
      id: `f${Date.now().toString(36)}${Math.random().toString(36).slice(2, 8)}`,
      name,
      type,
      size,
      kind,
      createdAt: Date.now(),
    },
  };
}

/* ---------- IndexedDB ---------- */

export function openAttachmentDb(idb = globalThis.indexedDB) {
  if (!idb) return Promise.reject(new Error('当前环境不支持本地附件存储（IndexedDB 不可用）。'));
  return new Promise((resolve, reject) => {
    let request;
    try {
      request = idb.open(ATTACHMENT_DB_NAME, ATTACHMENT_DB_VERSION);
    } catch (error) {
      reject(error);
      return;
    }
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains(ATTACHMENT_STORE)) {
        db.createObjectStore(ATTACHMENT_STORE, { keyPath: 'id' });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error || new Error('无法打开本地附件存储。'));
    request.onblocked = () => reject(new Error('本地附件存储被其他页面占用，请关闭旧页面后重试。'));
  });
}

function withStore(mode, run, idb = globalThis.indexedDB) {
  return openAttachmentDb(idb).then(
    (db) =>
      new Promise((resolve, reject) => {
        let tx;
        let request;
        try {
          tx = db.transaction(ATTACHMENT_STORE, mode);
          request = run(tx.objectStore(ATTACHMENT_STORE));
        } catch (error) {
          db.close();
          reject(error);
          return;
        }
        let result;
        if (request) {
          request.onsuccess = () => {
            result = request.result;
          };
        }
        tx.oncomplete = () => {
          db.close();
          resolve(result);
        };
        tx.onerror = () => {
          db.close();
          reject(tx.error || request?.error || new Error('附件存储操作失败。'));
        };
        tx.onabort = () => {
          db.close();
          reject(tx.error || new Error('附件存储操作被中断。'));
        };
      }),
  );
}

export function putAttachmentBlob(record) {
  if (!record?.id) return Promise.reject(new Error('附件缺少标识，无法保存。'));
  return withStore('readwrite', (store) => store.put(record)).then(() => true);
}

export function getAttachmentBlob(id) {
  if (!id) return Promise.resolve(null);
  return withStore('readonly', (store) => store.get(id)).then((value) => value || null);
}

export function deleteAttachmentBlob(id) {
  if (!id) return Promise.resolve(false);
  return withStore('readwrite', (store) => store.delete(id)).then(() => true);
}

export function deleteAttachmentBlobs(ids) {
  const list = (Array.isArray(ids) ? ids : []).filter(Boolean);
  if (!list.length) return Promise.resolve(0);
  return withStore('readwrite', (store) => {
    for (const id of list) store.delete(id);
    return null;
  }).then(() => list.length);
}

export function clearAttachmentBlobs() {
  return withStore('readwrite', (store) => store.clear()).then(() => true);
}

export function allAttachmentBlobs() {
  return withStore('readonly', (store) => store.getAll()).then((list) =>
    Array.isArray(list) ? list : [],
  );
}

/* ---------- dataURL（备份） ---------- */

export async function blobToDataUrl(blob) {
  if (!blob) throw new Error('附件数据为空。');
  const type = blob.type || 'application/octet-stream';
  let base64 = '';
  if (typeof FileReader === 'function') {
    base64 = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const result = String(reader.result || '');
        const comma = result.indexOf(',');
        resolve(comma >= 0 ? result.slice(comma + 1) : '');
      };
      reader.onerror = () => reject(reader.error || new Error('读取附件失败。'));
      reader.readAsDataURL(blob);
    });
  } else {
    const bytes = new Uint8Array(await blob.arrayBuffer());
    const chunks = [];
    const step = 0x8000;
    for (let offset = 0; offset < bytes.length; offset += step) {
      chunks.push(String.fromCharCode.apply(null, bytes.subarray(offset, offset + step)));
    }
    base64 = globalThis.btoa(chunks.join(''));
  }
  return `data:${type};base64,${base64}`;
}

export function dataUrlToBlob(dataUrl) {
  const match = /^data:([^;,]*)(;base64)?,(.*)$/s.exec(String(dataUrl ?? ''));
  if (!match) throw new Error('附件数据格式无效。');
  const type = match[1] || 'application/octet-stream';
  const body = match[3];
  if (!match[2]) {
    return new Blob([decodeURIComponent(body)], { type });
  }
  let binary;
  try {
    binary = globalThis.atob(body);
  } catch {
    throw new Error('附件数据不是有效的 base64。');
  }
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);
  return new Blob([bytes], { type });
}
