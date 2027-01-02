from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':360,'height':740}); errs=[]; pg.on('pageerror',lambda e:errs.append(str(e)))
    for pat in ['**/*cdn*','**/unpkg.com/**','**/fonts.*/**']: pg.route(pat,lambda r:r.abort())
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200); ev=pg.evaluate
    ev("""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();navGo('__home__')""")
    ids=ev("[...document.querySelectorAll('.tool-view')].map(e=>e.id)")
    bad=[]
    for i in ids:
        n=len(errs); ev(f"navGo('{i}')"); pg.wait_for_timeout(120)
        ov=ev("document.documentElement.scrollWidth-document.documentElement.clientWidth")
        vis=ev(f"getComputedStyle(document.getElementById('{i}')).display!=='none'")
        if ov>2 or len(errs)>n or not vis: bad.append((i,ov,vis,errs[n:]))
        pg.go_back(); pg.wait_for_timeout(120)
    print(len(ids),'screens; problems:',bad); print('errs',sorted(set(errs)))
    b.close()
