from playwright.sync_api import sync_playwright
STUB="""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();chatState().profile={username:'NAME',display_name:'NAME'}"""
with sync_playwright() as p:
    b=p.chromium.launch(args=['--disable-features=WebRtcHideLocalIpsWithMdns']); errs=[]
    def mk(n):
        pg=b.new_page(); pg.on('pageerror',lambda e:errs.append(str(e)+' | '+str(getattr(e,'stack',''))[:300]))
        for pat in ['**/*cdn*','**/unpkg.com/**','**/fonts.*/**']: pg.route(pat,lambda r:r.abort())
        pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1000); pg.evaluate(STUB.replace('NAME',n)); return pg
    A=mk('Alice'); B=mk('Bob')
    A.evaluate("nbOpen()"); A.evaluate("nbHost()"); A.wait_for_selector('#nbCode'); code=A.input_value('#nbCode'); print('offer len',len(code))
    B.evaluate("nbOpen()"); B.evaluate("nbJoin()"); B.wait_for_selector('#nbPaste'); B.fill('#nbPaste',code); B.click('text=Aage badho')
    B.wait_for_selector('#nbCode',timeout=10000); ans=B.input_value('#nbCode'); print('answer len',len(ans))
    A.fill('#nbPaste',ans); A.click('text=Aage badho')
    A.wait_for_selector('#nbMsgs',timeout=15000); B.wait_for_selector('#nbMsgs',timeout=15000)
    A.fill('#nbIn','hello bob'); A.keyboard.press('Enter'); B.wait_for_timeout(800)
    print('bob sees', B.evaluate("document.getElementById('nbMsgs').textContent"), '| bob header', B.evaluate("document.querySelector('#nbOv .nb-h b').textContent"))
    B.fill('#nbIn','hi alice'); B.click('#nbOv .nb-c button'); A.wait_for_timeout(800); print('alice header', A.evaluate("document.querySelector('#nbOv .nb-h b').textContent")); print('alice sees', A.evaluate("document.getElementById('nbMsgs').textContent"))
    print('errs',errs); b.close()
