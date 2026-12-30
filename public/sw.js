/* Daily Use Tool — service worker (offline support).
   Change VER whenever you want every phone to drop its old cache. */
const VER = 'v27';
const OTA = 'dut-ota';          // admin-published app versions live here (kept across VER changes)
const SHELL = 'dut-shell-' + VER;
const RUNTIME = 'dut-rt-' + VER;
const CORE = ['./', 'index.html', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png', 'apple-touch-icon.png'];
const LIBS = [
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js',
  'https://cdnjs.cloudflare.com/ajax/libs/exceljs/4.4.0/exceljs.min.js',
  'https://cdnjs.cloudflare.com/ajax/libs/jsbarcode/3.11.5/JsBarcode.all.min.js',
  'https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js',
  'https://cdnjs.cloudflare.com/ajax/libs/jszip/3.10.1/jszip.min.js',
  'https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:wght@400;500;600&display=swap'
];
const LIVE = /(supabase\.co|api\.anthropic\.com|open-meteo\.com|dictionaryapi\.dev|mymemory\.translated\.net|languagetool\.org|frankfurter\.app|nominatim\.openstreetmap\.org|weserv\.nl|tile\.openstreetmap\.org|google\.com\/search)/i;
const STATIC_CDN = /(cdn\.jsdelivr\.net|unpkg\.com|cdnjs\.cloudflare\.com|fonts\.googleapis\.com|fonts\.gstatic\.com)/i;

self.addEventListener('install', e => {
  e.waitUntil((async () => {
    const shell = await caches.open(SHELL);
    await Promise.allSettled(CORE.map(u => shell.add(u)));
    const rt = await caches.open(RUNTIME);
    await Promise.allSettled(LIBS.map(async u => { const r = await fetch(u, { mode: 'no-cors' }); await rt.put(u, r); }));
    self.skipWaiting();
  })());
});

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    const keep = [SHELL, RUNTIME, OTA];
    for (const k of await caches.keys()) if (k.startsWith('dut-') && !keep.includes(k)) await caches.delete(k);
    await self.clients.claim();
  })());
});

self.addEventListener('message', e => { if (e.data === 'skipWaiting') self.skipWaiting(); });

/* ---- OTA: the Admin Panel can publish a new app version; this serves it at the normal address.
   state = { use:build|null, pending:bool, fails:n, bad:[builds], trial:build|null }
   If a served build does not confirm a healthy start twice in a row, it is marked bad and the
   bundled (deployed) version is served again, so a broken update can never lock anyone out. ---- */
async function otaState() {
  try { const c = await caches.open(OTA); const r = await c.match('/__ota_state'); if (r) return await r.json(); } catch (e) {}
  return { use: null, pending: false, fails: 0, bad: [] };
}
async function otaSave(st) {
  const c = await caches.open(OTA);
  await c.put('/__ota_state', new Response(JSON.stringify(st), { headers: { 'content-type': 'application/json' } }));
}
async function bundledBuild() {
  try {
    const res = await fetch('index.html', { cache: 'no-store' });
    const head = (await res.text()).slice(0, 6000);
    const m = head.match(/<meta name="app-build" content="(\d+)"/);
    return m ? +m[1] : 0;
  } catch (e) { return -1; }
}
async function otaNavigate(e) {
  try {
    const st = await otaState();
    if (st.use && !(st.bad || []).includes(st.use)) {
      const c = await caches.open(OTA);
      const hit = await c.match('/__ota/' + st.use);
      if (hit) {
        if (st.pending) st.fails = (st.fails || 0) + 1;
        if (st.fails >= 2) {
          st.bad = (st.bad || []).concat(st.use); st.use = null; st.pending = false; st.fails = 0; delete st.trial;
          await otaSave(st);
        } else {
          st.pending = true; await otaSave(st);
          // if the deployed (bundled) file is now newer than this release, drop the release
          e.waitUntil((async () => {
            if (st.trial) return;
            const b = await bundledBuild();
            if (b >= st.use) { const s2 = await otaState(); s2.use = null; s2.pending = false; s2.fails = 0; await otaSave(s2); }
          })());
          return hit;
        }
      }
    }
  } catch (err) {}
  return networkFirst(e.request, SHELL, 'index.html');
}

async function networkFirst(req, cacheName, fallbackKey) {
  const cache = await caches.open(cacheName);
  try {
    const ctrl = new AbortController(); const t = setTimeout(() => ctrl.abort(), 5000);
    const res = await fetch(req, { signal: ctrl.signal }); clearTimeout(t);
    if (res && res.ok) cache.put(fallbackKey || req, res.clone());
    return res;
  } catch (err) {
    const hit = await cache.match(fallbackKey || req, { ignoreSearch: true }) || await caches.match('index.html') || await caches.match('./');
    if (hit) return hit;
    throw err;
  }
}

async function cacheFirst(req) {
  const cache = await caches.open(RUNTIME);
  const hit = await cache.match(req);
  if (hit) return hit;
  const res = await fetch(req);
  if (res && (res.ok || res.type === 'opaque')) cache.put(req, res.clone());
  return res;
}

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (LIVE.test(url.href)) return;                                   // live data: always network
  if (req.mode === 'navigate') { e.respondWith(otaNavigate(e)); return; }
  if (url.origin === self.location.origin) { e.respondWith(networkFirst(req, SHELL)); return; }
  if (STATIC_CDN.test(url.hostname)) { e.respondWith(cacheFirst(req)); return; }
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const c of all) { if ('focus' in c) return c.focus(); }
    if (self.clients.openWindow) return self.clients.openWindow('./');
  })());
});
