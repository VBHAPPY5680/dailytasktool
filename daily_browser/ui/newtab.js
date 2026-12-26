let D = null, edit = false;
const $ = id => document.getElementById(id);
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const BGS = [['aurora', 'linear-gradient(135deg,#1e3c72,#7b4397)'], ['sunset', 'linear-gradient(135deg,#ff9a56,#6a3093)'], ['ocean', 'linear-gradient(135deg,#2193b0,#6dd5ed)'], ['forest', 'linear-gradient(135deg,#134e5e,#71b280)'], ['midnight', 'linear-gradient(135deg,#0f2027,#2c5364)'], ['light', '#f4f6fb'], ['dark', '#15171c']];
const hostOf = u => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch (e) { return u; } };
const originOf = u => { try { return new URL(u).origin; } catch (e) { return ''; } };
async function save(p) { D.ntp = await ntp.set(p); paint(); }
function applyBody() {
  const n = D.ntp, b = document.body;
  b.className = 'bg-' + n.bg + ' sz-' + n.size + (n.bg === 'light' || (n.bg === 'color' && lum(n.color) > 0.62) ? ' t-light' : '') + (edit ? ' edit' : '');
  b.style.setProperty('--ac', n.accent); b.style.backgroundColor = ''; b.style.backgroundImage = '';
  if (n.bg === 'color') b.style.background = n.color;
  else b.style.background = '';
  if (n.bg === 'image' && n.bgUrl) { b.style.backgroundImage = 'url("' + n.bgUrl.replace(/"/g, '%22') + '")'; }
}
function lum(h) { const r = parseInt(h.slice(1, 3), 16), g = parseInt(h.slice(3, 5), 16), b = parseInt(h.slice(5, 7), 16); return (0.299 * r + 0.587 * g + 0.114 * b) / 255; }
function greet() { const h = new Date().getHours(), g = h < 5 ? 'Good night' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : h < 21 ? 'Good evening' : 'Good night'; return g + (D.ntp.name ? ', ' + D.ntp.name : ''); }
function tick() {
  const c = $('clock'), d = $('date'), g = $('greet'); if (!c) return; const t = new Date();
  c.textContent = t.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false }); d.textContent = t.toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'long' }); if (g) g.textContent = greet();
}
function icon(t) { return t.e ? esc(t.e) : '<img src="' + esc(originOf(t.u)) + '/favicon.ico" data-l="' + esc((t.t || hostOf(t.u))[0] || '?').toUpperCase() + '">'; }
function paint() {
  const n = D.ntp; applyBody(); let h = '';
  if (n.clock) h += '<div id="clock"></div><div id="date"></div>';
  h += '<div id="greet"' + (n.clock ? '' : ' style="margin-top:0"') + '></div>';
  if (n.search) h += '<form id="sbox"><span>🔎</span><input id="q" placeholder="' + esc(D.engineName) + ' se search karo ya address likho" autofocus autocomplete="off"/><small>' + esc(D.engineName) + '</small></form>';
  if (n.tiles) {
    h += '<h3>Shortcuts <button id="ed">' + (edit ? '✔ Done' : '✎ Edit') + '</button></h3><div id="tiles">' + n.list.map((t, i) => '<div class="tile" data-i="' + i + '"><div class="ic">' + icon(t) + '</div><div class="tn">' + esc(t.t || hostOf(t.u)) + '</div><div class="ed"><span data-a="l" title="Pehle">‹</span><span data-a="r" title="Baad me">›</span><span data-a="e" title="Edit">✎</span><span data-a="d" title="Hatao">✕</span></div></div>').join('')
      + '<div class="tile" id="add"><div class="ic">＋</div><div class="tn">Add</div></div></div>';
  }
  if (n.marks && D.bookmarks.length) h += '<h3>Bookmarks</h3><div class="chips">' + D.bookmarks.map(b => '<span class="chip" data-u="' + esc(b.url) + '" title="' + esc(b.url) + '">★ ' + esc(b.title || b.url) + '</span>').join('') + '</div>';
  if (n.recent && D.recent.length) h += '<h3>Recently visited</h3><div class="chips">' + D.recent.map(b => '<span class="chip" data-u="' + esc(b.url) + '" title="' + esc(b.url) + '">🕘 ' + esc(b.title || hostOf(b.url)) + '</span>').join('') + '</div>';
  $('wrap').innerHTML = h; tick();
  document.querySelectorAll('.ic img').forEach(im => { im.onerror = () => im.replaceWith(document.createTextNode(im.dataset.l)); });
  const f = $('sbox'); if (f) f.onsubmit = e => { e.preventDefault(); const q = $('q').value.trim(); if (q) ntp.search(q); };
  if ($('ed')) $('ed').onclick = () => { edit = !edit; paint(); };
  if ($('add')) $('add').onclick = () => tileForm(-1);
}
document.addEventListener('click', e => {
  const t = e.target.closest('.tile'), chip = e.target.closest('.chip');
  if (chip) return ntp.go(chip.dataset.u);
  if (!t || t.id === 'add') return;
  const i = +t.dataset.i, a = e.target.dataset.a, L = D.ntp.list.slice();
  if (edit && a) { e.stopPropagation(); if (a === 'd') L.splice(i, 1); else if (a === 'e') return tileForm(i); else { const j = a === 'l' ? i - 1 : i + 1; if (j < 0 || j >= L.length) return; [L[i], L[j]] = [L[j], L[i]]; } return save({ list: L }); }
  if (edit) return tileForm(i);
  ntp.go(L[i].u);
});
function tileForm(i) {
  const t = i >= 0 ? D.ntp.list[i] : { t: '', u: 'https://', e: '' };
  $('mbox').innerHTML = '<h3 style="margin:0 0 8px;text-transform:none;font-size:16px;opacity:1;justify-content:flex-start">' + (i >= 0 ? 'Shortcut edit' : 'Naya shortcut') + '</h3>Naam<input id="mt" value="' + esc(t.t) + '" maxlength="30"/>Website (https://…)<input id="mu" value="' + esc(t.u) + '"/>Emoji (optional)<input id="me" value="' + esc(t.e) + '" maxlength="4"/><div class="row"><button id="mc">Cancel</button><button class="pri" id="ms" style="background:var(--ac);color:#fff">Save</button></div>';
  $('modal').style.display = 'flex'; $('mt').focus();
  $('mc').onclick = () => $('modal').style.display = 'none';
  $('ms').onclick = () => {
    let u = $('mu').value.trim(); if (u && !/^https?:\/\//i.test(u)) u = 'https://' + u; if (!/^https?:\/\/.+\..+/.test(u) && !/^https?:\/\/localhost/.test(u)) { $('mu').style.borderColor = 'red'; return; }
    const L = D.ntp.list.slice(), it = { t: $('mt').value.trim() || hostOf(u), u: u, e: $('me').value.trim() }; if (i >= 0) L[i] = it; else L.push(it);
    $('modal').style.display = 'none'; save({ list: L });
  };
}
$('modal').onclick = e => { if (e.target === $('modal')) $('modal').style.display = 'none'; };
/* ---- customize drawer ---- */
function drawer() {
  const n = D.ntp, tg = (k, l) => '<label>' + l + '<input type="checkbox" data-k="' + k + '"' + (n[k] ? ' checked' : '') + '></label>';
  $('drawer').innerHTML = '<h2>Customize <button id="dx" style="padding:4px 10px">✕</button></h2>'
    + '<h4>Aapka naam</h4><input type="text" id="dn" maxlength="40" placeholder="Greeting me dikhega" value="' + esc(n.name) + '"/>'
    + '<h4>Sections</h4>' + tg('clock', '🕒 Clock & date') + tg('search', '🔎 Search box') + tg('tiles', '🧩 Shortcuts') + tg('marks', '🔖 Bookmarks') + tg('recent', '🕘 Recently visited')
    + '<h4>Shortcut size</h4><div class="seg">' + [['s', 'Chhota'], ['m', 'Medium'], ['l', 'Bada']].map(x => '<button data-sz="' + x[0] + '" class="' + (n.size === x[0] ? 'on' : '') + '">' + x[1] + '</button>').join('') + '</div>'
    + '<h4>Background</h4><div class="sw">' + BGS.map(b => '<i data-bg="' + b[0] + '" class="' + (n.bg === b[0] ? 'on' : '') + '" style="background:' + b[1] + '"></i>').join('') + '</div>'
    + '<label>Apna rang <input type="color" id="dc" value="' + n.color + '"></label>'
    + '<h4>Background photo</h4><input type="text" id="du" placeholder="Image URL (https://…)" value="' + (/^https?:/.test(n.bgUrl) ? esc(n.bgUrl) : '') + '"/><div style="display:flex;gap:8px;margin-top:8px"><button id="dus">URL lagao</button><button id="dup">Photo chuno…</button><input type="file" id="duf" accept="image/*" style="display:none"></div>'
    + '<h4>Accent rang</h4><label>Buttons / highlight <input type="color" id="da" value="' + n.accent + '"></label>'
    + '<div style="margin-top:18px;display:flex;gap:8px"><button id="dr">Reset</button><button class="pri" id="dd" style="flex:1">Done</button></div>';
  $('dx').onclick = $('dd').onclick = () => $('drawer').classList.remove('on');
  $('dn').oninput = () => save({ name: $('dn').value });
  $('drawer').querySelectorAll('input[data-k]').forEach(c => c.onchange = () => save({ [c.dataset.k]: c.checked }));
  $('drawer').querySelectorAll('[data-sz]').forEach(b => b.onclick = () => save({ size: b.dataset.sz }).then(drawer));
  $('drawer').querySelectorAll('[data-bg]').forEach(b => b.onclick = () => save({ bg: b.dataset.bg }).then(drawer));
  $('dc').oninput = () => save({ bg: 'color', color: $('dc').value }); $('da').oninput = () => save({ accent: $('da').value });
  $('dus').onclick = async () => { const u = $('du').value.trim(); if (/^https?:\/\//.test(u)) { await save({ bgUrl: u, bg: 'image' }); drawer(); } else $('du').style.borderColor = 'red'; };
  $('dup').onclick = () => $('duf').click();
  $('duf').onchange = () => {
    const f = $('duf').files[0]; if (!f) return; const rd = new FileReader();
    rd.onload = () => { const im = new Image(); im.onload = async () => { const s = Math.min(1, 1920 / im.width), c = document.createElement('canvas'); c.width = im.width * s; c.height = im.height * s; c.getContext('2d').drawImage(im, 0, 0, c.width, c.height); await save({ bgUrl: c.toDataURL('image/jpeg', 0.8), bg: 'image' }); drawer(); }; im.src = rd.result; };
    rd.readAsDataURL(f);
  };
  $('dr').onclick = async () => { if (confirm('Start page default par wapas?')) { await save({ reset: true }); drawer(); } };
}
$('gear').onclick = () => { drawer(); $('drawer').classList.add('on'); };
(async function () {
  D = await ntp.get(); paint(); setInterval(tick, 15000);
  if (location.hash === '#customize') $('gear').click();
})();
