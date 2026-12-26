const $ = id => document.getElementById(id); let dragId = null, S = null, popKind = '', lastTop = 0, findOpen = false, hist = [], sugIdx = -1;
const esc = s => String(s == null ? '' : s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
function fit() { const h = 82 + (S.bbar ? 30 : 0) + (findOpen ? 40 : 0); if (h !== lastTop) { lastTop = h; dub.call('top', h); } $('bbar').style.display = S.bbar ? 'flex' : 'none'; $('find').style.display = findOpen ? 'flex' : 'none'; }
function draw(s) {
  S = s; document.body.classList.toggle('incog', !!s.incog); $('side').classList.toggle('on', !!s.side);
  $('tabs').innerHTML = s.tabs.map(t => '<div draggable="true" class="tab' + (t.id === s.active ? ' on' : '') + (t.incog ? ' inc' : '') + (t.pinned ? ' pin' : '') + '" data-id="' + t.id + '" title="' + esc(t.title) + '">' + (t.loading ? '<div class="spin"></div>' : (t.incog ? '<span>🕶</span>' : (t.fav ? '<img src="' + esc(t.fav) + '">' : '<span>🌐</span>'))) + '<span class="t">' + esc(t.title) + '</span>' + (t.muted ? '<span>🔇</span>' : (t.audible ? '<span>🔊</span>' : '')) + '<span class="x" data-x="' + t.id + '">✕</span></div>').join('') + '<button id="plus" title="Naya tab (Ctrl+T)">+</button>';
  $('plus').onclick = () => dub.call('new');
  $('tabs').querySelectorAll('.tab').forEach(el => { el.ondragstart = e => { dragId = +el.dataset.id; el.classList.add('drag'); e.dataTransfer.effectAllowed = 'move'; }; el.ondragend = () => { el.classList.remove('drag'); document.querySelectorAll('.tab.over').forEach(x => x.classList.remove('over')); }; el.ondragover = e => { if (dragId != null) { e.preventDefault(); el.classList.add('over'); } }; el.ondragleave = () => el.classList.remove('over'); el.ondrop = e => { e.preventDefault(); const b = +el.dataset.id; if (dragId != null && dragId !== b) dub.call('move', { id: dragId, before: b }); dragId = null; }; });
  $('eng').textContent = s.engineName + ' ▾';
  $('back').disabled = !s.canBack; $('fwd').disabled = !s.canFwd; $('rel').textContent = s.loading ? '✕' : '⟳';
  $('star').textContent = s.starred ? '★' : '☆'; $('star').style.color = s.starred ? '#f5a623' : '';
  $('dl').style.color = s.downloads.some(d => d.state === 'progress') ? '#4f8cff' : '';
  if (document.activeElement !== $('url')) $('url').value = s.url;
  const lk = $('lock'); lk.className = ''; lk.textContent = '';
  if (/^https:/.test(s.url)) lk.textContent = '🔒'; else if (/^http:/.test(s.url)) { lk.textContent = 'Not secure'; lk.className = 'warn'; } else if (/^file:/.test(s.url)) lk.textContent = '📄';
  const z = $('zoomc'); z.style.display = s.zoom !== 100 ? '' : 'none'; z.textContent = '🔍 ' + s.zoom + '%';
  $('bbar').innerHTML = s.bookmarks.length ? s.bookmarks.map(b => '<span class="c" data-u="' + esc(b.url) + '" title="' + esc(b.url) + '">' + esc(b.title || b.url) + '</span>').join('') : '<small>Bookmarks yahan dikhenge — ☆ dabao ya Ctrl+D.</small>';
  const fn = $('fn'); fn.textContent = s.find ? (s.find.matches ? s.find.active + '/' + s.find.matches : '0 mila') : '';
  fit();
  if (popKind === 'dl') renderPop('dl');
}
$('tabs').onclick = e => { const x = e.target.dataset.x; if (x) return dub.call('close', +x); const t = e.target.closest('.tab'); if (t) dub.call('activate', +t.dataset.id); };
$('tabs').onauxclick = e => { const t = e.target.closest('.tab'); if (t && e.button === 1) dub.call('close', +t.dataset.id); };
$('tabs').oncontextmenu = e => { e.preventDefault(); const t = e.target.closest('.tab'); if (t) dub.call('tabMenu', +t.dataset.id); };
$('tabs').ondblclick = e => { if (e.target.id === 'tabs') dub.call('new'); };
$('bbar').onclick = e => { const c = e.target.closest('.c'); if (c) dub.call('open', c.dataset.u); };
$('bbar').onauxclick = e => { const c = e.target.closest('.c'); if (c && e.button === 1) dub.call('openNew', c.dataset.u); };
$('back').onclick = () => dub.call('back'); $('fwd').onclick = () => dub.call('fwd'); $('rel').onclick = () => dub.call('reload'); $('home').onclick = () => dub.call('home');
$('side').onclick = () => dub.call('side');
$('star').onclick = () => dub.call('star'); $('zoomc').onclick = () => dub.call('zoom', 0);

/* ----- address bar + suggestions ----- */
async function loadHist() { try { hist = await dub.call('history'); } catch (e) {} }
function hideSug() { $('sug').style.display = 'none'; sugIdx = -1; if (!popKind) dub.call('popup', false); }
function showSug() {
  const q = $('url').value.trim().toLowerCase(); if (!q) return hideSug();
  const seen = {}, out = [];
  S.bookmarks.forEach(b => { if ((b.url + ' ' + b.title).toLowerCase().includes(q) && !seen[b.url]) { seen[b.url] = 1; out.push({ u: b.url, t: b.title, k: '★' }); } });
  hist.forEach(h => { if ((h.url + ' ' + (h.title || '')).toLowerCase().includes(q) && !seen[h.url]) { seen[h.url] = 1; out.push({ u: h.url, t: h.title || h.url, k: '' }); } });
  const rows = out.slice(0, 6);
  $('sug').innerHTML = '<div class="r" data-q="1"><span>🔎 ' + esc($('url').value) + '</span><small>' + esc(S.engineName) + ' search</small></div>' + rows.map(r => '<div class="r" data-u="' + esc(r.u) + '"><span>' + (r.k || '🕘') + ' ' + esc(r.t) + '</span><small>' + esc(r.u.replace(/^https?:\/\//, '').slice(0, 40)) + '</small></div>').join('');
  const b = $('omni').getBoundingClientRect(), sg = $('sug'); sg.style.left = b.left + 'px'; sg.style.width = b.width + 'px'; sg.style.top = (b.bottom + 4) + 'px'; sg.style.display = 'block'; sugIdx = -1;
  dub.call('popup', true);
}
$('url').oninput = showSug;
$('url').onfocus = () => { $('url').select(); loadHist(); };
$('url').onblur = () => setTimeout(hideSug, 120);
$('url').onkeydown = e => {
  const rows = [...$('sug').querySelectorAll('.r')], open = $('sug').style.display === 'block';
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { if (!open) return; e.preventDefault(); sugIdx = (sugIdx + (e.key === 'ArrowDown' ? 1 : -1) + rows.length) % rows.length; rows.forEach((r, i) => r.classList.toggle('hot', i === sugIdx)); const r = rows[sugIdx]; if (r && r.dataset.u) $('url').value = r.dataset.u; return; }
  if (e.key === 'Enter') { const r = rows[sugIdx], v = (r && r.dataset.u) || $('url').value; hideSug(); dub.call('go', v); $('url').blur(); }
  if (e.key === 'Escape') { hideSug(); $('url').value = S.url; $('url').blur(); }
};
$('sug').onmousedown = e => { e.preventDefault(); const r = e.target.closest('.r'); if (!r) return; const v = r.dataset.u || $('url').value; hideSug(); dub.call('go', v); $('url').blur(); };

/* ----- find in page ----- */
function openFind() { findOpen = true; fit(); $('fq').focus(); $('fq').select(); }
function closeFind() { findOpen = false; fit(); dub.call('find', { stop: true }); }
$('fq').oninput = () => dub.call('find', { text: $('fq').value, next: false });
$('fq').onkeydown = e => { if (e.key === 'Enter') dub.call('find', { text: $('fq').value, next: true, forward: !e.shiftKey }); if (e.key === 'Escape') closeFind(); };
$('fnx').onclick = () => dub.call('find', { text: $('fq').value, next: true, forward: true });
$('fp').onclick = () => dub.call('find', { text: $('fq').value, next: true, forward: false });
$('fx').onclick = closeFind;

/* ----- popups ----- */
function fmt(n) { return n > 1048576 ? (n / 1048576).toFixed(1) + ' MB' : Math.round(n / 1024) + ' KB'; }
async function renderPop(kind) {
  let h = '';
  if (kind === 'bm') h = '<h4>Bookmarks</h4>' + (S.bookmarks.length ? S.bookmarks.map(b => '<div class="r" data-u="' + esc(b.url) + '"><span>' + esc(b.title) + '</span><small data-un="' + esc(b.url) + '">✕</small></div>').join('') : '<div class="r"><small>Abhi koi bookmark nahi — ☆ dabao.</small></div>') + '<hr><div class="r" data-a="bbar"><span>Bookmarks bar ' + (S.bbar ? 'chhupao' : 'dikhao') + '</span></div>';
  else if (kind === 'eng') h = '<h4>Search engine chuno</h4>' + S.engines.map(e => '<div class="r' + (S.engine === e[0] ? ' sel' : '') + '" data-e="' + e[0] + '"><span>' + esc(e[1]) + '</span>' + (S.engine === e[0] ? '✓' : '') + '</div>').join('') + '<h4>Custom (URL, %s = search text)</h4><input type="text" id="cust" placeholder="https://site.com/search?q=%s" value="' + esc(S.custom || '') + '"/><div class="r" id="custOk"><span>Custom use karo</span></div>';
  else if (kind === 'dl') h = '<h4>Downloads <a href="#" data-a="dlclear" style="float:right">Clear</a></h4>' + (S.downloads.length ? S.downloads.map(d => '<div class="r" style="display:block" data-dl="' + d.id + '"><div style="display:flex;gap:8px"><span>' + esc(d.name) + '</span><small>' + (d.state === 'done' ? 'Open' : d.state === 'progress' ? (d.total ? Math.round(d.got * 100 / d.total) + '%' : fmt(d.got)) : esc(d.state)) + '</small><small data-dls="' + d.id + '" title="Folder me dikhao">📂</small></div>' + (d.state === 'progress' ? '<div class="bar"><i style="width:' + (d.total ? Math.round(d.got * 100 / d.total) : 30) + '%"></i></div>' : '') + '</div>').join('') : '<div class="r"><small>Koi download nahi.</small></div>');
  else if (kind === 'hist') { const hs = await dub.call('history'); h = '<h4>History <a href="#" data-a="histclear" style="float:right">Clear</a></h4>' + (hs.length ? hs.slice(0, 120).map(b => '<div class="r" data-u="' + esc(b.url) + '"><span>' + esc(b.title || b.url) + '</span></div>').join('') : '<div class="r"><small>History khali hai.</small></div>'); }
  else if (kind === 'menu') {
    const hm = S.home.mode, st = S.startup, tick = on => on ? '✓' : '';
    h = '<div class="r" data-a="new"><span>➕ New tab</span><small>Ctrl+T</small></div><div class="r" data-a="incog"><span>🕶 New incognito tab</span><small>Ctrl+Shift+N</small></div><div class="r" data-a="reopen"><span>↩ Reopen closed tab</span><small>Ctrl+Shift+T</small></div><hr>'
      + '<div class="r" data-a="find"><span>🔍 Find in page</span><small>Ctrl+F</small></div><div class="r" data-a="print"><span>🖨 Print</span><small>Ctrl+P</small></div><div class="r" data-a="source"><span>📜 View page source</span><small>Ctrl+U</small></div><div class="r" data-a="devtools"><span>🛠 Developer tools</span><small>F12</small></div><div class="r" data-a="fs"><span>⛶ Fullscreen</span><small>F11</small></div>'
      + '<div class="z"><b>Zoom ' + S.zoom + '%</b><button data-a="zout">−</button><button data-a="zreset">100%</button><button data-a="zin">+</button></div><hr>'
      + '<h4>Home page / naya tab</h4><div class="r' + (hm === 'newtab' ? ' sel' : '') + '" data-h="newtab"><span>Customizable start page</span>' + tick(hm === 'newtab') + '</div><div class="r' + (hm === 'dut' ? ' sel' : '') + '" data-h="dut"><span>Daily Use Tool</span>' + tick(hm === 'dut') + '</div><div class="r' + (hm === 'url' ? ' sel' : '') + '" data-h="url"><span>Custom URL</span>' + tick(hm === 'url') + '</div><input type="text" id="homeUrl" placeholder="https://..." value="' + esc(S.home.url || '') + '"/><div class="r" data-a="homeurl"><span>Is URL ko home banao</span></div>'
      + '<h4>Browser khulne par</h4><div class="r' + (st === 'home' ? ' sel' : '') + '" data-s="home"><span>Home page kholo</span>' + tick(st === 'home') + '</div><div class="r' + (st === 'restore' ? ' sel' : '') + '" data-s="restore"><span>Pichhle tabs wapas kholo</span>' + tick(st === 'restore') + '</div><hr>'
      + '<div class="r" data-a="bbar"><span>🔖 Bookmarks bar</span>' + tick(S.bbar) + '</div><h4>Side panel (Daily Use Tool)</h4><div class="z"><b>Chaudai</b>' + [320, 380, 480].map(w => '<button data-sw="' + w + '">' + ({ 320: 'Patla', 380: 'Medium', 480: 'Chauda' }[w]) + (S.sideW === w ? ' ✓' : '') + '</button>').join('') + '</div><div class="r" data-a="adblock"><span>🛡 Ad / tracker blocker</span>' + tick(S.adblock) + '<small>' + S.blocked + ' blocked</small></div><div class="r" data-a="cleardata"><span>🧹 Clear history, cookies & cache</span></div>'
      + '<div class="r" data-a="customize"><span>🎨 Start page customize karo</span></div>';
  }
  $('pop').innerHTML = h; $('pop').style.display = 'block';
}
async function showPop(kind) { if (popKind === kind) return closePop(); popKind = kind; hideSug(); dub.call('popup', true); await renderPop(kind); }
function closePop() { popKind = ''; $('pop').style.display = 'none'; dub.call('popup', false); }
$('bm').onclick = () => showPop('bm'); $('hist').onclick = () => showPop('hist'); $('eng').onclick = () => showPop('eng'); $('dl').onclick = () => showPop('dl'); $('menu').onclick = () => showPop('menu');
const A = {
  new: () => dub.call('new'), incog: () => dub.call('new', true), reopen: () => dub.call('reopen'), find: () => openFind(), print: () => dub.call('print'), source: () => dub.call('source'), devtools: () => dub.call('devtools'), fs: () => dub.call('fullscreen'),
  bbar: () => dub.call('settings', { bbar: !S.bbar }).then(() => renderPop(popKind)),
  dlclear: () => dub.call('dlClear'), histclear: async () => { await dub.call('clearHistory'); renderPop('hist'); },
  cleardata: async () => { if (confirm('History, cookies aur cache saaf kar dun? (Sites se logout ho jaoge)')) { await dub.call('clearData'); } },
  customize: () => dub.call('openNew', 'file://' + location.pathname.replace(/index\.html$/, 'newtab.html') + '#customize'),
  zin: () => dub.call('zoom', 1).then(() => setTimeout(() => renderPop('menu'), 120)), zout: () => dub.call('zoom', -1).then(() => setTimeout(() => renderPop('menu'), 120)), zreset: () => dub.call('zoom', 0).then(() => setTimeout(() => renderPop('menu'), 120)),
  adblock: () => dub.call('settings', {}).then(() => dub.call('adblock', !S.adblock)).then(() => setTimeout(() => renderPop('menu'), 150)),
  homeurl: async () => { const ok = await dub.call('settings', { home: { mode: 'url', url: $('homeUrl').value.trim() } }); if (!ok) $('homeUrl').style.borderColor = 'red'; else renderPop('menu'); }
};
const keepOpen = { adblock: 1, bbar: 1, zin: 1, zout: 1, zreset: 1, homeurl: 1, histclear: 1, dlclear: 1 };
$('pop').onclick = async e => {
  const t = e.target, row = t.closest('.r');
  if (t.dataset.un) { e.stopPropagation(); await dub.call('unstar', t.dataset.un); return renderPop('bm'); }
  if (t.dataset.dls) { e.stopPropagation(); return dub.call('dlShow', +t.dataset.dls); }
  if (t.id === 'custOk' || (row && row.id === 'custOk')) { const ok = await dub.call('engine', { id: 'custom', custom: $('cust').value.trim() }); if (ok) closePop(); else $('cust').style.borderColor = 'red'; return; }
  if (t.dataset.sw) { await dub.call('sideW', +t.dataset.sw); return setTimeout(() => renderPop('menu'), 150); }
  if (!row && t.dataset.a) { e.preventDefault(); A[t.dataset.a] && A[t.dataset.a](); return; }
  if (t.dataset.a && !row) return;
  if (!row) return;
  if (row.dataset.e) { await dub.call('engine', { id: row.dataset.e }); return closePop(); }
  if (row.dataset.h) { if (row.dataset.h !== 'url') { await dub.call('settings', { home: { mode: row.dataset.h } }); return renderPop('menu'); } return $('homeUrl').focus(); }
  if (row.dataset.s) { await dub.call('settings', { startup: row.dataset.s }); return renderPop('menu'); }
  if (row.dataset.dl) { return dub.call('dlOpen', +row.dataset.dl); }
  if (row.dataset.u) { dub.call('open', row.dataset.u); return closePop(); }
  const a = row.dataset.a; if (a && A[a]) { await A[a](); if (!keepOpen[a]) closePop(); }
};
document.addEventListener('keydown', e => { if (e.key === 'Escape' && popKind) closePop(); });
document.addEventListener('mousedown', e => { if (popKind && !e.target.closest('#pop') && !e.target.closest('#bar')) closePop(); });
dub.onCmd(c => { if (c.cmd === 'find') openFind(); else if (c.cmd === 'url') { $('url').focus(); $('url').select(); } else if (c.cmd === 'history') showPop('hist'); else if (c.cmd === 'dl') { popKind = ''; showPop('dl'); } });
dub.on(draw); dub.call('state').then(draw);

(function(){ const mq = window.matchMedia('(prefers-color-scheme: dark)'); const f = () => document.body.classList.toggle('dark', mq.matches); f(); mq.addEventListener('change', f); })();
