DAILY BROWSER (Chromium based) - v1.2

NAYA v1.2: Daily Use Tool side panel (🛠 button / Ctrl+Shift+D, chaudai ⋮ menu me), ad/tracker blocker (⋮ menu se on/off),
  tabs ko drag karke reorder, dark mode (system ke saath), window ka size yaad rakhna.

START PAGE (naya tab / home) - poori tarah customizable (🎨 button, neeche right):
  naam + greeting, clock, search box, shortcuts (add / edit / hatao / order / size), bookmarks, recently visited,
  background (7 gradients, apna rang, URL se photo ya apni photo upload), accent rang, reset.
  Home button ko Daily Use Tool ya apni URL par bhi set kar sakte ho (⋮ menu -> Home page).

BROWSER FEATURES
  Tabs (pin, duplicate, mute, close others, reopen closed), incognito tabs (Ctrl+Shift+N, history/cookies save nahi),
  address bar + suggestions (history/bookmarks) + lock/"Not secure" indicator, search engine chuno (Google/Bing/DuckDuckGo/Brave/Yahoo/Ecosia/YouTube/custom),
  find in page (Ctrl+F), zoom (Ctrl +/-/0), print (Ctrl+P), view source (Ctrl+U), developer tools (F12), fullscreen (F11),
  bookmarks + bookmarks bar (Ctrl+Shift+B), history (Ctrl+H), downloads list (Ctrl+J), right-click menu (links, images, text, spelling, inspect),
  permission prompts (mic/camera/location), startup: home ya pichhle tabs wapas, clear browsing data.
  Shortcuts: Ctrl+T/W/L/R/D/Tab/1-9, Ctrl+Shift+T reopen, Alt+Left/Right/Home.

CHALANE KE LIYE:  npm install  ->  npm start          (Node 18+ chahiye)
.exe / .dmg / AppImage: GitHub par is folder ko push karo -> Actions -> "Build Daily Browser" -> Run workflow -> Artifacts me installer.
Windows par local: npm run build:win  (dist/ me installer).

Limits: Chrome extensions aur Chrome account sync nahi. Electron version time-time par update karte raho (security).
Daily Browser ka data (cookies, bookmarks, history) Chrome se alag apne profile me rehta hai.

SABSE SIMPLE INSTALL (GitHub se, laptop par kuch install kiye bina):
 1) github.com par naya repo banao, is folder ki saari files upload karo.
 2) Actions tab -> "Build Daily Browser" -> Run workflow.
 3) 10 min baad run khol ke Artifacts se "DailyBrowser-windows-latest" download karo -> DailyBrowser-Setup.exe double-click -> install (Desktop shortcut ban jata hai).
