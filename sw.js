/**
 * WORKTIME Service Worker (sw.js)
 * Network-First caching strategy to ensure live updates and zero stale UI.
 */

const CACHE_NAME = 'worktime-cache-v62-rel-1.5.7';
const APP_SHELL = [
  './',
  './index.html',
  './css/worktime.css?v=62',
  './js/app.js?v=62',
  './assets/chitholding-logo.svg',
  './assets/chitholding-logo-white.svg',
  './assets/chithole-icon.png',
  './assets/chithole-splash-logo.webp',
  './manifest.webmanifest'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => {
      return cache.addAll(APP_SHELL);
    }).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) => {
      return Promise.all(
        keys.filter((key) => key !== CACHE_NAME).map((key) => caches.delete(key))
      );
    }).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;

  const reqUrl = new URL(event.request.url);
  // Let cross-origin requests (Google Fonts, etc.) bypass Service Worker directly
  if (reqUrl.origin !== self.location.origin) return;

  // Never cache API calls, /download portal page, or large installer downloads — always hit live server
  if (
    reqUrl.pathname.includes('/api/') ||
    reqUrl.pathname === '/download' ||
    reqUrl.pathname === '/download.html' ||
    reqUrl.pathname.startsWith('/downloads/')
  ) {
    return;
  }

  // Instant Stale-While-Revalidate for normal app launch (eliminates 1s black screen on iOS),
  // while ?_upd= explicit updates always go Network-First to grab the newest version immediately.
  if (event.request.mode === 'navigate') {
    const isExplicitUpdate = reqUrl.searchParams.has('_upd');
    if (isExplicitUpdate) {
      event.respondWith(
        fetch(new Request(event.request, { cache: 'no-store' }))
          .then((networkResponse) => {
            if (networkResponse && networkResponse.status === 200) {
              const clone = networkResponse.clone();
              caches.open(CACHE_NAME).then((cache) => cache.put('./index.html', clone)).catch(() => {});
            }
            return networkResponse;
          })
          .catch(() => caches.match('./index.html'))
      );
      return;
    }

    event.respondWith(
      caches.open(CACHE_NAME).then(async (cache) => {
        const cached = (await cache.match(event.request)) || (await cache.match('./index.html'));
        const networkPromise = fetch(new Request(event.request, { cache: 'no-store' }))
          .then((networkResponse) => {
            if (networkResponse && networkResponse.status === 200) {
              cache.put('./index.html', networkResponse.clone()).catch(() => {});
            }
            return networkResponse;
          })
          .catch(() => cached);
        return cached || networkPromise;
      })
    );
    return;
  }

  // Cache-first for immutable assets/images and versioned CSS/JS (?v=...)
  // so <link rel="stylesheet" href="css/worktime.css?v=..."> never blocks iOS first paint with a 1s black screen!
  const isImmutableAsset =
    reqUrl.pathname.startsWith('/assets/') ||
    ((reqUrl.pathname.startsWith('/css/') || reqUrl.pathname.startsWith('/js/')) && reqUrl.searchParams.has('v'));

  if (isImmutableAsset) {
    event.respondWith(
      caches.match(event.request).then((cached) => {
        if (cached) return cached;
        return fetch(event.request).then((networkResponse) => {
          if (networkResponse && networkResponse.status === 200) {
            const clone = networkResponse.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone)).catch(() => {});
          }
          return networkResponse;
        });
      })
    );
    return;
  }

  event.respondWith(
    fetch(event.request)
      .then((networkResponse) => {
        if (networkResponse && networkResponse.status === 200) {
          const clone = networkResponse.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone)).catch(() => {});
        }
        return networkResponse;
      })
      .catch(async () => {
        const cached = await caches.match(event.request);
        if (cached) return cached;
        return fetch(event.request, { cache: 'reload' });
      })
  );
});
