// Custom offline service worker for FinHealth.
// PRECACHE is generated after `flutter build web` by scripts/prepare_web_build.ps1.
'use strict';

const CACHE = 'finhealth-203a287a-84eb9bfe';

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    let precache = ['./', './index.html', './manifest.json', './flutter_bootstrap.js', './main.dart.js'];
    try {
      const response = await fetch('./precache-manifest.json', { cache: 'no-cache' });
      if (response.ok) precache = await response.json();
    } catch (_) {
      // Fall back to the core list; fetch caching will fill the rest.
    }
    await cache.addAll(precache);
    self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key)));
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin) return;

  if (event.request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      try {
        return await fetch(event.request);
      } catch (_) {
        return (await cache.match('./index.html')) || (await cache.match('./'));
      }
    })());
    return;
  }

  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const cached =
      (await cache.match(event.request)) ||
      (await cache.match(url.pathname)) ||
      (await cache.match(new URL(url.pathname, self.registration.scope).href));
    if (cached) return cached;
    const response = await fetch(event.request);
    if (response.ok) await cache.put(event.request, response.clone());
    return response;
  })());
});

// Flutter picks the CanvasKit build at runtime (iOS Safari and Chrome use the
// chromium variant, other engines the default one). Pre-caching both would add
// ~7 MB nobody uses, so the page reports what it actually loaded after the
// first frame and we cache exactly that for offline use.
self.addEventListener('message', (event) => {
  const data = event.data;
  if (!data || data.type !== 'cache-urls' || !Array.isArray(data.urls)) return;
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    await Promise.all(
      data.urls.map(async (url) => {
        try {
          if (await cache.match(url)) return;
          const response = await fetch(url);
          if (response.ok) await cache.put(url, response);
        } catch (_) {
          // A failed seed only costs the next online visit, not correctness.
        }
      }),
    );
  })());
});

