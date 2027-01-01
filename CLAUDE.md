# Daily Use Tool — working notes (read this first, saves tokens)

Owner: Vikrant. Reply in **Hinglish**. Personal tool (not for his company). Live: https://vbhappy5680.github.io/dailytasktool/ (GitHub Pages, deploys on every push to `main`, ~1 min).
Backend: Supabase project `ilihekcqxmdcuctfodbw` (free tier -> can pause; if "Failed to fetch": Restore project). SQL lives in `supabase/` (`supabase_fix_login.sql` is idempotent; fixes RLS recursion errors).

## Standing rules from the user
- (build 73) Sidebar is REMOVED (hidden in DOM, still the data source). Navigation = Home + 📚 Modules page (`modulesPanel`, tab in Account hub + topbar 📚 + ⋮ menu) + Home search (`xsRun`, modules+content). No bottom nav. Keep Home simple. Login is mandatory (no guest mode).
- Admin-only features visible only to the owner; per-user tool permissions (ACC_GROUPS / canAccess); admin can create/edit/disable/delete accounts.
- Ignore the old "polish list". Build zips only when asked. Files sent to user must be <= 30 MB.
- Use `tools/release.sh` to ship: user wants changes live without manual upload.

## Layout
- `public/index.html` — the whole app (~1.2 MB, single file). `public/sw.js` (cache VER), `manifest.webmanifest`, icons.
- `daily_browser/` — Electron browser. Windows installer: Actions -> "Build Daily Browser" (browser.yml).
- `docs/MAP.md` — auto-generated map (build blocks, tool panels, functions with line numbers). `python3 tools/map.py` regenerates.
- `tools/check.py` — JS syntax + duplicate ids + div balance. `tools/release.sh "msg"` — bump build + sw VER, check, map, commit, push.
- `tests/*.py` — Playwright checks (run from repo root: `python3 tests/t42_features.py`). They stub login (see below).

## How to edit WITHOUT reading the file
1. `grep -n "function NAME" public/index.html` or look in docs/MAP.md, then `sed -n START,+40p`.
2. Make changes with a small Python patch script (`s.replace(old,new,1)` with `assert old in s`). New "build" code goes right before the line `asLoadCfg(); ggLoad();`.
3. **One definition per function** (build 62): never wrap/reassign existing functions. Edit the function body in place (`grep -n "function NAME"` then `sed -n`). Check with: no `X = function` reassignments of declared functions, no duplicate `function X(`.
4. Run `python3 tools/check.py`, then a Playwright test, then `tools/release.sh "what changed"`.

## Test login stub (page is gated until Supabase login)
```js
document.getElementById('loginGate').style.display='none'; document.body.classList.remove('gated');
ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']}; accApply();
```
Sandbox cannot reach Supabase/Cloudflare/most hosts; fetch to external CDNs fails (harmless).

## Key facts
- Tools are `tool1..tool33` (+hubs). TOOL_NAMES, ACC_GROUPS (10 categories), sidebar `data-cat` groups must stay in sync when adding a module.
- Cloud sync: `CLOUD_SYNCED_KEYS` -> table `user_data(data_type, content jsonb)`. Settings (sidebar order/fold, avatar, language, widgets, hints, period reminder cfg) sync as one object via `ST_KEYS` / `daily_settings_sync`.
- Admin-controlled UI settings: `app_settings` keys (`ui_anim`, `home_layout`, ...) must be in the SQL allow-list policy.
- Home sections: HL_SECS (admin can hide/reorder). UI language: `daily_ui_lang` + dictionary `UL_D` (add pairs to translate more labels).
- Period reminders: `pdRemCheck()` (app must be open/background; no server push).
- Bump `VER` in sw.js on releases (release.sh does it).

## Token-saving habits
- Never `cat`/Read the full index.html. Use grep/sed ranges. Batch independent commands in one call.
- User said: no need to send/show images (screenshots) for every task. Verify with DOM/text checks in Playwright; take a screenshot only for a real visual bug, and don't attach images to replies unless asked.
- Reuse tests; don't rewrite them. Keep replies short; show only what the user must act on.
