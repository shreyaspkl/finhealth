// Custom offline service worker for FinHealth.
// PRECACHE is generated after `flutter build web` by scripts/prepare_web_build.ps1.
'use strict';

const CACHE = 'finhealth-v2';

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
