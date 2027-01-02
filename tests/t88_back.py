from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':400,'height':800}); errs=[]; pg.on('pageerror',lambda e:errs.append(str(e)))
    for pat in ['**/*cdn*','**/unpkg.com/**','**/fonts.*/**']: pg.route(pat,lambda r:r.abort())
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200); ev=pg.evaluate
    ev("""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();navGo('__home__')""")
    cur=lambda: ev("window._curTool")
    def back(): pg.go_back(); pg.wait_for_timeout(350)
    ev("navGo('tool7')"); ev("navGo('tool8')"); print('A tool8:',cur())
    back(); print('back ->',cur(),'(tool7)'); back(); print('back ->',cur(),'(home)')
    ev("navGo('tool7')"); ev("showChooser()"); print('in-app home:',cur(),'depth',ev("NAV.cur.d"),'(0)')
    ev("navGo('tool8')"); back(); print('after home->tool8->back',cur(),'(home)')
    ev("navGo('accountPanel')"); ev("navGo('modulesPanel')"); ev("navGo('settingsPanel')"); back(); print('tabs back ->',cur(),'(home)')
    ev("navGo('tool17')"); ev("nbOpen()"); print('nbOv open',ev("navVis('nbOv')")); back(); print('overlay closed',not ev("navVis('nbOv')"),'still',cur(),'(tool17)'); back(); print('then back ->',cur(),'(home)')
    ev("navGo('tool30')"); ev("document.getElementById('chatApp').classList.add('open-chat')"); back(); print('chat room closed', not ev("document.getElementById('chatApp').classList.contains('open-chat')"), 'still', cur(),'(tool30)')
    ev("navGo('tool9')"); ev("navGo('__home__')"); ev("navGo('tool10')"); pg.wait_for_timeout(700); print('queued nav:',cur(),'(tool10) d',ev("NAV.cur.d")); back(); print('back ->',cur(),'(home)')
    print('errs',errs); b.close()
