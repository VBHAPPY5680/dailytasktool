// Daily Browser - Chromium (Electron) based browser.
// Tabs, incognito, address bar + suggestions, find, zoom, print, bookmarks (+bar), history, downloads,
// right-click menus, customizable start page, settings. Home/new tab = customizable start page.
const { app, BrowserWindow, WebContentsView, ipcMain, session, shell, dialog, Menu, clipboard } = require('electron');
const path = require('path');
const fs = require('fs');
const { pathToFileURL } = require('url');

const HOME = process.env.DUT_URL || 'https://dailyusetool.pages.dev';
const NTP = pathToFileURL(path.join(__dirname, 'ui', 'newtab.html')).href;
const HOME_HOST = (function () { try { return new URL(HOME).host; } catch (e) { return ''; } })();
const ENGINES = { google: ['Google', 'https://www.google.com/search?q='], bing: ['Bing', 'https://www.bing.com/search?q='], duckduckgo: ['DuckDuckGo', 'https://duckduckgo.com/?q='], brave: ['Brave', 'https://search.brave.com/search?q='], yahoo: ['Yahoo', 'https://search.yahoo.com/search?p='], ecosia: ['Ecosia', 'https://www.ecosia.org/search?q='], youtube: ['YouTube', 'https://www.youtube.com/results?search_query='] };
const BASE_TOP = 82;
const DEF = () => ({
  bookmarks: [], history: [], adblock: true, blocked: 0, side: { on: false, w: 380 }, win: { w: 1280, h: 820, max: false }, engine: 'google', custom: '', home: { mode: 'newtab', url: '' }, bbar: true, startup: 'home', last: [],
  ntp: {
    name: '', clock: true, search: true, tiles: true, marks: true, recent: true, bg: 'aurora', bgUrl: '', color: '#2a5298', accent: '#4f8cff', size: 'm',
    list: [
      { t: 'Daily Use Tool', u: HOME, e: '🛠️' }, { t: 'Google', u: 'https://www.google.com', e: '🔎' }, { t: 'YouTube', u: 'https://www.youtube.com', e: '▶️' },
      { t: 'Gmail', u: 'https://mail.google.com', e: '✉️' }, { t: 'WhatsApp', u: 'https://web.whatsapp.com', e: '💬' }, { t: 'GitHub', u: 'https://github.com', e: '🐙' }
    ]
  }
});

if (!app.requestSingleInstanceLock()) app.quit();

let win = null, tabs = [], active = null, nextId = 1, TOPH = BASE_TOP, htmlFs = false, closed = [], dls = [], dlId = 1, findRes = null, store = DEF();
const storeFile = () => path.join(app.getPath('userData'), 'browser-data.json');
function loadStore() {
  let saved = {}; try { saved = JSON.parse(fs.readFileSync(storeFile(), 'utf8')) || {}; } catch (e) {}
  const d = DEF(); store = Object.assign(d, saved);
  store.ntp = Object.assign(DEF().ntp, saved.ntp || {}); store.home = Object.assign(DEF().home, saved.home || {}); store.side = Object.assign(DEF().side, saved.side || {}); store.win = Object.assign(DEF().win, saved.win || {});
}
let saveT = null;
function saveStore() { clearTimeout(saveT); saveT = setTimeout(() => { try { fs.writeFileSync(storeFile(), JSON.stringify(store)); } catch (e) {} }, 300); }

function cleanUA() {
  return session.defaultSession.getUserAgent().replace(/\s*Electron\/\S+/i, '').replace(/\s*daily-browser\/\S+/i, '').replace(/\s*Daily Browser\/\S+/i, '');
}
function homeTarget() {
  if (store.home.mode === 'dut') return HOME;
  if (store.home.mode === 'url' && /^https?:\/\//i.test(store.home.url || '')) return store.home.url;
  return NTP;
}
const isNtp = u => String(u || '').indexOf(NTP) === 0;
function searchBase() { if (store.engine === 'custom' && /^https?:\/\/.+/.test(store.custom || '')) return store.custom; return (ENGINES[store.engine] || ENGINES.google)[1]; }
function searchUrl(t) { const b = searchBase(); return b.indexOf('%s') >= 0 ? b.replace('%s', encodeURIComponent(t)) : b + encodeURIComponent(t); }
function toUrl(t) {
  t = String(t || '').trim(); if (!t) return homeTarget();
  if (/^(https?|file|about|chrome|view-source|data|devtools):/i.test(t)) return t;
  if (!/\s/.test(t) && (/^localhost(:\d+)?(\/|$)/i.test(t) || /^[\w-]+(\.[\w-]+)+(:\d+)?(\/.*)?$/.test(t))) return 'http' + (/^localhost/i.test(t) ? '' : 's') + '://' + t;
  return searchUrl(t);
}
const curTab = () => tabs.find(t => t.id === active);
const cur = () => { const t = curTab(); return t && t.view.webContents; };
const zoomPct = wc => Math.round(Math.pow(1.2, wc.getZoomLevel()) * 100);

function state() {
  const a = curTab(), wc = a && a.view.webContents;
  return {
    tabs: tabs.map(t => ({ id: t.id, title: isNtp(t.url) ? 'New tab' : (t.title || 'New tab'), loading: t.loading, url: t.url, fav: t.fav, incog: t.incog, pinned: t.pinned, audible: t.audible, muted: t.muted })),
    active, url: a ? (isNtp(a.url) || /^data:/.test(a.url) ? '' : a.url) : '', ntp: !!(a && isNtp(a.url)), incog: !!(a && a.incog),
    canBack: !!(wc && wc.navigationHistory.canGoBack()), canFwd: !!(wc && wc.navigationHistory.canGoForward()), loading: !!(a && a.loading),
    starred: !!(a && store.bookmarks.some(b => b.url === a.url)), bookmarks: store.bookmarks, bbar: store.bbar, home: store.home, startup: store.startup,
    zoom: wc ? zoomPct(wc) : 100, side: store.side.on, sideW: store.side.w, adblock: store.adblock, blocked: store.blocked, find: findRes, downloads: dls,
    engine: store.engine, engineName: store.engine === 'custom' ? 'Custom' : (ENGINES[store.engine] || ENGINES.google)[0], engines: Object.keys(ENGINES).map(k => [k, ENGINES[k][0]]), custom: store.custom
  };
}
let persistT = null;
function persistLast() {
  clearTimeout(persistT);
  persistT = setTimeout(() => {
    store.last = tabs.filter(t => !t.incog && (/^https?:/.test(t.url) || isNtp(t.url))).map(t => t.url).slice(0, 30);
    saveStore();
  }, 800);
}
function push() { if (win && !win.isDestroyed()) win.webContents.send('dub:state', state()); persistLast(); }
function ui(cmd, arg) { if (win && !win.isDestroyed()) { win.webContents.focus(); win.webContents.send('dub:cmd', { cmd, arg }); } }
function layout() {
  if (!win || win.isDestroyed()) return; const [w, h] = win.getContentSize(), top = htmlFs ? 0 : TOPH;
  const sw = (store.side.on && !htmlFs && side) ? Math.min(store.side.w, Math.max(0, w - 320)) : 0;
  tabs.forEach(t => t.view.setBounds(t.id === active ? { x: 0, y: top, width: w - sw, height: Math.max(0, h - top) } : { x: 0, y: top, width: 0, height: 0 }));
  if (side) { side.setBounds(sw ? { x: w - sw, y: top, width: sw, height: Math.max(0, h - top) } : { x: 0, y: top, width: 0, height: 0 }); side.setVisible(!!sw && !popupOpen); }
}
let side = null, popupOpen = false;
function toggleSide(on) {
  store.side.on = typeof on === 'boolean' ? on : !store.side.on;
  if (store.side.on && !side) {
    side = new WebContentsView({ webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true } });
    side.webContents.setUserAgent(cleanUA()); win.contentView.addChildView(side);
    side.webContents.setWindowOpenHandler(d => { if (/^https?:/i.test(d.url)) newTab(d.url); return { action: 'deny' }; });
    side.webContents.loadURL(HOME);
  }
  saveStore(); layout(); push();
}

function setZoom(wc, lvl) { wc.setZoomLevel(Math.max(-3, Math.min(5, lvl))); push(); }
function newTab(url, o) {
  o = o || {};
  const view = new WebContentsView({ webPreferences: { partition: o.incog ? 'incog' : undefined, preload: path.join(__dirname, 'ntppreload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: true } });
  const t = { id: nextId++, view, title: '', url: '', loading: false, fav: '', incog: !!o.incog, pinned: false, audible: false, muted: false };
  const wc = view.webContents; wc.setUserAgent(cleanUA());
  tabs.push(t); win.contentView.addChildView(view);
  wc.on('page-title-updated', (e, title) => { t.title = title; push(); });
  wc.on('page-favicon-updated', (e, f) => { t.fav = f[0] || ''; push(); });
  wc.on('did-start-loading', () => { t.loading = true; push(); });
  wc.on('did-stop-loading', () => { t.loading = false; push(); });
  wc.on('did-navigate', (e, u) => {
    t.url = u; findRes = null;
    if (!t.incog && /^https?:/.test(u)) { store.history.unshift({ url: u, title: wc.getTitle(), t: Date.now() }); store.history = store.history.slice(0, 1000); saveStore(); }
    push();
  });
  wc.on('did-navigate-in-page', (e, u, main) => { if (main) { t.url = u; push(); } });
  wc.on('audio-state-changed', () => { try { t.audible = wc.isCurrentlyAudible(); push(); } catch (e) {} });
  wc.on('found-in-page', (e, r) => { findRes = { active: r.activeMatchOrdinal, matches: r.matches }; push(); });
  wc.on('zoom-changed', (e, dir) => setZoom(wc, wc.getZoomLevel() + (dir === 'in' ? 0.5 : -0.5)));
  wc.on('enter-html-full-screen', () => { htmlFs = true; win.setFullScreen(true); layout(); });
  wc.on('leave-html-full-screen', () => { htmlFs = false; win.setFullScreen(false); layout(); });
  wc.setWindowOpenHandler(d => { if (/^https?:/i.test(d.url)) newTab(d.url, { incog: t.incog }); return { action: 'deny' }; });
  wc.on('before-input-event', (e, i) => { if (i.type === 'keyDown' && shortcut(i)) e.preventDefault(); });
  wc.on('context-menu', (e, p) => pageMenu(t, p));
  wc.on('did-fail-load', (e, code, desc, u, main) => { if (main && code !== -3) wc.loadURL('data:text/html,' + encodeURIComponent('<body style="font-family:system-ui;text-align:center;padding:12vh 20px;color:#444"><h2>Page khul nahi paya</h2><p>' + desc + '</p><p style="color:#999">' + u + '</p></body>')); });
  t.url = toUrl(url || ''); wc.loadURL(t.url);
  if (!o.bg) activate(t.id); else push();
  return t;
}
function activate(id) { active = id; findRes = null; layout(); const t = curTab(); if (t) t.view.webContents.focus(); push(); }
function closeTab(id) {
  const i = tabs.findIndex(t => t.id === id); if (i < 0) return; const t = tabs[i];
  if (!t.incog && /^https?:/.test(t.url)) { closed.push(t.url); closed = closed.slice(-15); }
  win.contentView.removeChildView(t.view); try { t.view.webContents.close(); } catch (e) {}
  tabs.splice(i, 1);
  if (!tabs.length) { newTab(); return; }
  if (active === id) activate(tabs[Math.min(i, tabs.length - 1)].id); else push();
}
function go(t) { const w = cur(); if (!w) return; const u = toUrl(t); curTab().url = u; w.loadURL(u); w.focus(); }
function toggleStar() {
  const t = curTab(); if (!t || !/^(https?|file):/.test(t.url)) return;
  const i = store.bookmarks.findIndex(b => b.url === t.url);
  if (i >= 0) store.bookmarks.splice(i, 1); else store.bookmarks.push({ url: t.url, title: t.title || t.url });
  saveStore(); push();
}
function zoomKey(d) { const w = cur(); if (!w) return; setZoom(w, d === 0 ? 0 : w.getZoomLevel() + d * 0.5); }
function toggleFs() { if (win) win.setFullScreen(!win.isFullScreen()); }
function shortcut(i) {
  const c = i.control || i.meta, k = (i.key || '').toLowerCase(), sh = i.shift;
  if (c && sh && k === 't') { if (closed.length) newTab(closed.pop()); return true; }
  if (c && sh && k === 'n') { newTab(null, { incog: true }); return true; }
  if (c && sh && k === 'd') { toggleSide(); return true; }
  if (c && sh && k === 'b') { store.bbar = !store.bbar; saveStore(); push(); return true; }
  if (c && sh && k === 'i' || k === 'f12') { const w = cur(); w && w.openDevTools({ mode: 'right' }); return true; }
  if (c && k === 't') { newTab(); return true; }
  if (c && k === 'w') { closeTab(active); return true; }
  if (c && k === 'l') { ui('url'); return true; }
  if (c && k === 'f') { ui('find'); return true; }
  if (c && k === 'h') { ui('history'); return true; }
  if (c && k === 'j') { ui('dl'); return true; }
  if (c && k === 'p') { const w = cur(); w && w.print(); return true; }
  if (c && k === 'u') { const t = curTab(); if (t && /^https?:/.test(t.url)) newTab('view-source:' + t.url); return true; }
  if (c && (k === '+' || k === '=')) { zoomKey(1); return true; }
  if (c && (k === '-' || k === '_')) { zoomKey(-1); return true; }
  if (c && k === '0') { zoomKey(0); return true; }
  if (k === 'f11') { toggleFs(); return true; }
  if ((c && k === 'r') || k === 'f5') { const w = cur(); w && w.reload(); return true; }
  if (c && k === 'd') { toggleStar(); return true; }
  if (c && k === 'tab') { const n = tabs.findIndex(t => t.id === active); activate(tabs[(n + (sh ? tabs.length - 1 : 1)) % tabs.length].id); return true; }
  if (i.alt && k === 'arrowleft') { const w = cur(); w && w.navigationHistory.canGoBack() && w.navigationHistory.goBack(); return true; }
  if (i.alt && k === 'arrowright') { const w = cur(); w && w.navigationHistory.canGoForward() && w.navigationHistory.goForward(); return true; }
  if (i.alt && k === 'home') { go(''); return true; }
  if (c && /^[1-9]$/.test(k)) { const t = tabs[k === '9' ? tabs.length - 1 : +k - 1]; if (t) activate(t.id); return true; }
  return false;
}

/* ---------- menus ---------- */
function pageMenu(t, p) {
  const wc = t.view.webContents, items = [];
  if (p.misspelledWord) { (p.dictionarySuggestions || []).slice(0, 4).forEach(s => items.push({ label: s, click: () => wc.replaceMisspelling(s) })); if (items.length) items.push({ type: 'separator' }); }
  if (p.linkURL) items.push({ label: 'Open link in new tab', click: () => newTab(p.linkURL, { bg: true, incog: t.incog }) }, { label: 'Open link in incognito tab', click: () => newTab(p.linkURL, { incog: true }) }, { label: 'Copy link address', click: () => clipboard.writeText(p.linkURL) }, { type: 'separator' });
  if (p.mediaType === 'image' && p.srcURL) items.push({ label: 'Open image in new tab', click: () => newTab(p.srcURL, { bg: true }) }, { label: 'Save image as…', click: () => wc.downloadURL(p.srcURL) }, { label: 'Copy image address', click: () => clipboard.writeText(p.srcURL) }, { type: 'separator' });
  if (p.isEditable) items.push({ role: 'cut' }, { role: 'copy' }, { role: 'paste' }, { role: 'selectAll' }, { type: 'separator' });
  else if (p.selectionText) { const s = p.selectionText.trim(); items.push({ role: 'copy' }, { label: 'Search “' + s.slice(0, 24) + (s.length > 24 ? '…' : '') + '”', click: () => newTab(searchUrl(s), { incog: t.incog }) }, { type: 'separator' }); }
  items.push({ label: 'Back', enabled: wc.navigationHistory.canGoBack(), click: () => wc.navigationHistory.goBack() }, { label: 'Forward', enabled: wc.navigationHistory.canGoForward(), click: () => wc.navigationHistory.goForward() }, { label: 'Reload', click: () => wc.reload() }, { type: 'separator' },
    { label: 'Save page as bookmark', click: () => { activate(t.id); toggleStar(); } }, { label: 'Print…', click: () => wc.print() });
  if (/^https?:/.test(t.url)) items.push({ label: 'View page source', click: () => newTab('view-source:' + t.url) });
  items.push({ label: 'Inspect', click: () => wc.inspectElement(p.x, p.y) });
  Menu.buildFromTemplate(items).popup({ window: win });
}
function tabMenu(id) {
  const t = tabs.find(x => x.id === id); if (!t) return; const wc = t.view.webContents, i = tabs.indexOf(t);
  Menu.buildFromTemplate([
    { label: 'New tab', click: () => newTab() }, { label: 'Reload', click: () => wc.reload() },
    { label: 'Duplicate', click: () => newTab(t.url, { incog: t.incog }) },
    { label: t.pinned ? 'Unpin tab' : 'Pin tab', click: () => { t.pinned = !t.pinned; if (t.pinned) { tabs.splice(i, 1); tabs.unshift(t); } push(); } },
    { label: t.muted ? 'Unmute site' : 'Mute site', click: () => { t.muted = !t.muted; wc.setAudioMuted(t.muted); push(); } },
    { type: 'separator' }, { label: 'Close', enabled: !t.pinned, click: () => closeTab(id) },
    { label: 'Close other tabs', click: () => tabs.slice().filter(x => x.id !== id && !x.pinned).forEach(x => closeTab(x.id)) },
    { label: 'Close tabs to the right', click: () => tabs.slice(i + 1).filter(x => !x.pinned).forEach(x => closeTab(x.id)) },
    { type: 'separator' }, { label: 'Reopen closed tab', enabled: closed.length > 0, click: () => newTab(closed.pop()) }
  ]).popup({ window: win });
}

/* ---------- downloads ---------- */
function uniquePath(dir, name) {
  let p = path.join(dir, name), n = 1; const ext = path.extname(name), base = path.basename(name, ext);
  while (fs.existsSync(p)) p = path.join(dir, base + ' (' + (n++) + ')' + ext); return p;
}
const AD_HOSTS = new Set(['doubleclick.net', 'googlesyndication.com', 'googleadservices.com', 'adservice.google.com', 'adnxs.com', 'taboola.com', 'outbrain.com', 'criteo.com', 'criteo.net', 'pubmatic.com', 'rubiconproject.com', 'openx.net', 'scorecardresearch.com', 'quantserve.com', 'hotjar.com', 'amazon-adsystem.com', 'adsrvr.org', 'moatads.com', '2mdn.net', 'popads.net', 'propellerads.com', 'exoclick.com', 'onclickads.net', 'adsterra.com', 'mgid.com', 'revcontent.com', 'casalemedia.com', 'smartadserver.com', 'yieldmo.com', 'teads.tv', 'adform.net', 'serving-sys.com', 'bidswitch.net', 'media.net', 'zedo.com', 'advertising.com']);
function isAdHost(h) { const p = h.split('.'); for (let i = 0; i < p.length - 1; i++) if (AD_HOSTS.has(p.slice(i).join('.'))) return true; return false; }
function setupSession(ses, incog) {
  ses.setUserAgent(cleanUA());
  ses.webRequest.onBeforeRequest({ urls: ['http://*/*', 'https://*/*'] }, (d, cb) => {
    if (store.adblock && d.resourceType !== 'mainFrame') { let h = ''; try { h = new URL(d.url).hostname; } catch (e) {} if (h && isAdHost(h)) { store.blocked++; if ((store.blocked & 15) === 0) { saveStore(); push(); } return cb({ cancel: true }); } }
    cb({});
  });
  ses.on('will-download', (e, item) => {
    const p = uniquePath(app.getPath('downloads'), item.getFilename()); item.setSavePath(p);
    const d = { id: dlId++, name: path.basename(p), path: p, total: item.getTotalBytes(), got: 0, state: 'progress' };
    dls.unshift(d); dls = dls.slice(0, 30);
    item.on('updated', (ev, st) => { d.got = item.getReceivedBytes(); d.total = item.getTotalBytes(); d.state = st === 'interrupted' ? 'failed' : (item.isPaused() ? 'paused' : 'progress'); push(); });
    item.once('done', (ev, st) => { d.state = st === 'completed' ? 'done' : st; if (d.state === 'done') d.got = d.total || d.got; push(); });
    push(); ui('dl');
  });
  const asked = {};
  ses.setPermissionRequestHandler((wc, perm, cb, d) => {
    if (['fullscreen', 'clipboard-sanitized-write', 'pointerLock'].includes(perm)) return cb(true);
    let host = ''; try { host = new URL(d.requestingUrl || wc.getURL()).host; } catch (e) {}
    if (host === HOME_HOST) return cb(['media', 'notifications', 'geolocation', 'clipboard-read'].includes(perm));
    const key = host + '|' + perm; if (key in asked) return cb(asked[key]);
    dialog.showMessageBox(win, { type: 'question', buttons: ['Allow', 'Block'], defaultId: 1, cancelId: 1, message: host + ' ko "' + perm + '" ki permission chahiye' })
      .then(r => { asked[key] = r.response === 0; cb(asked[key]); });
  });
}

/* ---------- IPC: browser chrome ---------- */
const H = (n, f) => ipcMain.handle('dub:' + n, (e, a) => { if (!win || e.sender !== win.webContents) return; return f(a); });
H('new', incog => { newTab(null, { incog: !!incog }); });
H('close', id => closeTab(id)); H('activate', id => activate(id)); H('tabMenu', id => tabMenu(id)); H('reopen', () => { if (closed.length) newTab(closed.pop()); });
H('go', t => go(t));
H('back', () => { const w = cur(); w && w.navigationHistory.canGoBack() && w.navigationHistory.goBack(); });
H('fwd', () => { const w = cur(); w && w.navigationHistory.canGoForward() && w.navigationHistory.goForward(); });
H('reload', () => { const w = cur(), t = curTab(); if (w) t.loading ? w.stop() : w.reload(); });
H('home', () => go(''));
H('star', () => toggleStar());
H('unstar', u => { store.bookmarks = store.bookmarks.filter(b => b.url !== u); saveStore(); push(); });
H('open', u => { const w = cur(); if (w) { curTab().url = u; w.loadURL(u); } });
H('openNew', u => newTab(u));
H('history', () => store.history.slice(0, 300));
H('clearHistory', () => { store.history = []; saveStore(); push(); });
H('clearData', async () => { store.history = []; saveStore(); try { await session.defaultSession.clearStorageData(); await session.defaultSession.clearCache(); } catch (e) {} push(); return true; });
H('state', () => state());
H('popup', open => { popupOpen = !!open; const a = curTab(); if (a) a.view.setVisible(!open); layout(); });
H('side', o => toggleSide(o));
H('sideW', w => { if ([320, 380, 480].includes(w)) { store.side.w = w; saveStore(); layout(); push(); } });
H('adblock', on => { store.adblock = !!on; saveStore(); push(); });
H('move', a => { const i = tabs.findIndex(t => t.id === a.id); if (i < 0) return; const t = tabs[i]; tabs.splice(i, 1); let j = a.before == null ? tabs.length : tabs.findIndex(x => x.id === a.before); if (j < 0) j = tabs.length; const np = tabs.filter(x => x.pinned).length; if (t.pinned) j = Math.min(j, np); else j = Math.max(j, np); tabs.splice(j, 0, t); push(); });
H('top', h => { TOPH = Math.max(60, Math.min(300, +h || BASE_TOP)); layout(); });
H('engine', a => { if (a.id === 'custom') { if (!/^https?:\/\/.+/.test(a.custom || '')) return false; store.engine = 'custom'; store.custom = a.custom; } else if (ENGINES[a.id]) store.engine = a.id; else return false; saveStore(); push(); return true; });
H('find', a => {
  const w = cur(); if (!w) return;
  if (a.stop || !a.text) { w.stopFindInPage('clearSelection'); findRes = null; push(); return; }
  if (a.next) w.findInPage(a.text, { forward: a.forward !== false, findNext: true }); else w.findInPage(a.text);
});
H('zoom', d => zoomKey(d));
H('print', () => { const w = cur(); w && w.print(); });
H('devtools', () => { const w = cur(); w && w.openDevTools({ mode: 'right' }); });
H('fullscreen', () => toggleFs());
H('source', () => { const t = curTab(); if (t && /^https?:/.test(t.url)) newTab('view-source:' + t.url); });
H('settings', p => {
  if (p.home && ['newtab', 'dut', 'url'].includes(p.home.mode)) { if (p.home.mode === 'url' && !/^https?:\/\/.+/i.test(p.home.url || '')) return false; store.home = { mode: p.home.mode, url: p.home.url || '' }; }
  if (typeof p.bbar === 'boolean') store.bbar = p.bbar;
  if (['home', 'restore'].includes(p.startup)) store.startup = p.startup;
  saveStore(); push(); return true;
});
H('dlOpen', id => { const d = dls.find(x => x.id === id); if (d && d.state === 'done') shell.openPath(d.path); });
H('dlShow', id => { const d = dls.find(x => x.id === id); if (d) shell.showItemInFolder(d.path); });
H('dlClear', () => { dls = dls.filter(d => d.state === 'progress'); push(); });

/* ---------- IPC: start page ---------- */
const NT = (n, f) => ipcMain.handle('ntp:' + n, (e, a) => { if (!isNtp(e.sender.getURL())) return; return f(a, e.sender); });
NT('get', (a, sender) => {
  const seen = {}, recent = []; for (const h of store.history) { if (seen[h.url] || isNtp(h.url)) continue; seen[h.url] = 1; recent.push({ url: h.url, title: h.title }); if (recent.length >= 8) break; }
  return { ntp: store.ntp, engineName: store.engine === 'custom' ? 'Custom' : (ENGINES[store.engine] || ENGINES.google)[0], bookmarks: store.bookmarks.slice(0, 12), recent, dut: HOME, incog: !!(tabs.find(t => t.view.webContents === sender) || {}).incog };
});
NT('set', p => {
  const A = store.ntp; if (!p || typeof p !== 'object') return A;
  if (p.reset) { store.ntp = DEF().ntp; saveStore(); return store.ntp; }
  ['clock', 'search', 'tiles', 'marks', 'recent'].forEach(k => { if (typeof p[k] === 'boolean') A[k] = p[k]; });
  if (typeof p.name === 'string') A.name = p.name.slice(0, 40);
  if (typeof p.bg === 'string' && /^(aurora|sunset|ocean|forest|midnight|light|dark|color|image)$/.test(p.bg)) A.bg = p.bg;
  if (typeof p.bgUrl === 'string' && (p.bgUrl === '' || /^https?:\/\//.test(p.bgUrl) || /^data:image\//.test(p.bgUrl)) && p.bgUrl.length < 2500000) A.bgUrl = p.bgUrl;
  if (/^#[0-9a-f]{6}$/i.test(p.color || '')) A.color = p.color;
  if (/^#[0-9a-f]{6}$/i.test(p.accent || '')) A.accent = p.accent;
  if (['s', 'm', 'l'].includes(p.size)) A.size = p.size;
  if (Array.isArray(p.list)) A.list = p.list.slice(0, 40).map(x => ({ t: String(x.t || '').slice(0, 30), u: String(x.u || '').slice(0, 500), e: String(x.e || '').slice(0, 4) })).filter(x => x.u === HOME || /^https?:\/\//.test(x.u));
  saveStore(); return A;
});
NT('go', (u, sender) => { if (!(u === HOME || /^https?:\/\//i.test(u || ''))) return; const t = tabs.find(x => x.view.webContents === sender); if (t) { t.url = u; sender.loadURL(u); } });
NT('search', (q, sender) => { const t = tabs.find(x => x.view.webContents === sender); if (t && String(q || '').trim()) { t.url = toUrl(q); sender.loadURL(t.url); } });

function create() {
  loadStore(); Menu.setApplicationMenu(null);
  win = new BrowserWindow({
    width: store.win.w, height: store.win.h, minWidth: 480, minHeight: 360, title: 'Daily Browser', backgroundColor: '#f1f3f4', autoHideMenuBar: true,
    icon: path.join(__dirname, 'build', 'icon.png'),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true }
  });
  if (store.win.max) win.maximize();
  let wt = null; const keepWin = () => { clearTimeout(wt); wt = setTimeout(() => { if (!win || win.isDestroyed() || win.isFullScreen()) return; store.win.max = win.isMaximized(); if (!store.win.max) { const b = win.getBounds(); store.win.w = b.width; store.win.h = b.height; } saveStore(); }, 600); };
  win.on('resize', keepWin); win.on('maximize', keepWin); win.on('unmaximize', keepWin);
  win.loadFile(path.join(__dirname, 'ui', 'index.html'));
  ['resize', 'maximize', 'unmaximize', 'enter-full-screen', 'leave-full-screen'].forEach(ev => win.on(ev, layout));
  win.webContents.on('before-input-event', (e, i) => { if (i.type === 'keyDown' && shortcut(i)) e.preventDefault(); });
  let started = false;
  win.webContents.on('did-finish-load', () => {
    if (!started) {
      started = true;
      if (store.startup === 'restore' && store.last.length) store.last.forEach(u => newTab(u, { bg: true })), activate(tabs[0].id); else newTab();
    }
    push();
  });
  setupSession(session.defaultSession); setupSession(session.fromPartition('incog'), true);
  win.on('closed', () => { win = null; });
}
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.on('web-contents-created', (e, wc) => { if (wc.getType() === 'webview') e.preventDefault(); });
app.whenReady().then(create);
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
app.on('activate', () => { if (!win) create(); });
