const CACHE_NAME = 'shiji-shell-v22';
const SHELL = [
  './',
  './index.html',
  './styles.css',
  './assets/fonts/shiji-serif-600.woff2',
  './assets/sounds/shiji-reminder.wav',
  './manifest.webmanifest',
  './icon.svg',
  './icon-maskable.svg',
  './apple-touch-icon.png',
  './src/app.js',
  './src/lunar.js',
  './src/lunar-data.js',
  './src/model.js',
  './src/nav.js',
  './src/navigation.js',
  './src/gantt-export.js',
  './src/icons.js',
  './src/weather.js',
  './src/markdown.js',
  './src/ai.js',
  './src/assistant-actions.js',
  './src/attachments.js',
  './src/speech.js',
  './src/sync.js',
  './src/sync-merge.js',
  './src/reimbursement.js',
  './src/reminder-sound.js',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) => cache.addAll(SHELL))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((key) => key !== CACHE_NAME).map((key) => caches.delete(key))),
      )
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin) return;

  event.respondWith(
    caches.match(event.request).then((cached) => {
      const network = fetch(event.request)
        .then((response) => {
          if (response && response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(event.request, copy));
          }
          return response;
        })
        .catch(() => cached || caches.match('./index.html'));
      return cached || network;
    }),
  );
});
