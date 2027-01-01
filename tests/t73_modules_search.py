from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':420,'height':860}); errs=[]
    pg.on('pageerror',lambda e:errs.append(str(e)))
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200)
    ev=pg.evaluate
    ev("""document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();
    const st=chatState();st.uid='me';st.booted=true;st.friends=[{user_id:'f1',username:'dost',display_name:'Rahul',status:'accepted'}];st.last={};st.unread={};navGo('__home__');waRender()""")
    pg.wait_for_timeout(300)
    pg.keyboard.press('Control+k'); pg.wait_for_timeout(200)
    print('focused', ev("document.activeElement.tagName+' '+(document.activeElement.closest('.cf-search')?'home-search':'other')"))
    pg.keyboard.type('period',delay=30); pg.wait_for_timeout(200)
    print('value', ev("document.querySelector('#waHome .cf-search input').value"), 'focus kept', ev("!!document.activeElement.closest('.cf-search')"))
    print('res', ev("[...document.querySelectorAll('#xsRes .xs-g,#xsRes .xs-r')].map(e=>e.textContent.trim())"))
    pg.screenshot(path='/tmp/s1.png')
    pg.keyboard.press('Enter'); pg.wait_for_timeout(300); print('went', ev("document.getElementById('topbarTitle').textContent"))
    ev("navGo('modulesPanel')"); pg.wait_for_timeout(300); print('mods tiles', ev("document.querySelectorAll('.mod-t').length"), 'groups', ev("document.querySelectorAll('.mod-g').length"))
    pg.screenshot(path='/tmp/s2.png')
    print('sidebar visible', ev("!!document.getElementById('sidebar').offsetParent"), 'toggle', ev("!!document.getElementById('sidebarToggle').offsetParent"))
    print(errs); b.close()
