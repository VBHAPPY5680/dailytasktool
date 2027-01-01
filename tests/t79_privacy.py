from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); ctx=b.new_context(viewport={'width':420,'height':860}); pg=ctx.new_page(); errs=[]
    pg.on('pageerror',lambda e:errs.append(str(e)))
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200)
    ev=pg.evaluate
    ev("""currentUser={id:'u1',email:'a@b.com',created_at:'2026-08-01T00:00:00Z'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();
    document.getElementById('authLoggedOut').style.display='none';document.getElementById('authLoggedIn').style.display='block';avApply();navGo('accountPanel')""")
    pg.wait_for_timeout(300)
    print('card', ev("!!document.querySelector('.acc-c .acc-ct') && [...document.querySelectorAll('.acc-ct')].map(e=>e.textContent.trim())"))
    ev("lkStart('set')")
    for k in '1234': pg.click(f'#lkOv .lk-k button:text-is("{k}")')
    pg.click('#lkOv .acc-acts button'); pg.wait_for_timeout(100)
    for k in '1234': pg.click(f'#lkOv .lk-k button:text-is("{k}")')
    pg.click('#lkOv .acc-acts button'); pg.wait_for_timeout(300)
    print('lock saved', ev("!!localStorage.getItem('daily_applock')"), 'overlay hidden', ev("getComputedStyle(document.getElementById('lkOv')).display"))
    pg.reload(); pg.wait_for_timeout(1200)
    print('locked on reload', ev("getComputedStyle(document.getElementById('lkOv')).display"))
    for k in '9999': pg.click(f'#lkOv .lk-k button:text-is("{k[0]}")')
    pg.wait_for_timeout(300); print('wrong msg', ev("document.getElementById('lkM').textContent"))
    for k in '1234': pg.click(f'#lkOv .lk-k button:text-is("{k}")')
    pg.wait_for_timeout(400); print('unlocked', ev("getComputedStyle(document.getElementById('lkOv')).display"))
    ev("csSet('rr',0);csSet('ty',0);csSet('on',0)"); print('privacy', ev("JSON.stringify(csGet())"))
    print(errs); b.close()
