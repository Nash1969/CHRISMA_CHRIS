'use strict';

// No player data, game responses or outdated application bundles in Cache Storage.
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET' || request.mode !== 'navigate') return;
  const url = new URL(request.url);
  const root = new URL(self.registration.scope);
  if (url.origin !== root.origin ||
      (url.pathname !== root.pathname && url.pathname !== root.pathname + 'index.html')) return;

  event.respondWith(fetch(request).catch(() => new Response(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>CHRISMA CHRIS</title>
<style>
body{background:#08271f;color:#fff4dc;margin:0;display:grid;place-items:center;min-height:100dvh;font:17px/1.5 system-ui;text-align:center}
main{max-width:22rem;padding:2rem}h1{font:700 2rem Georgia;color:#f6d698}
button{background:#f6d698;color:#08271f;font:inherit;font-weight:bold;border:0;border-radius:2rem;padding:.75rem 2rem}
</style></head>
<body><main><h1>CHRISMA CHRIS</h1><p>Connect to the internet to rejoin your game.</p>
<button onclick="location.reload()">Try again</button></main></body></html>`, {
    status: 503,
    headers: {'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store'}
  })));
});
