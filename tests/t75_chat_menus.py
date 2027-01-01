from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':420,'height':860}); errs=[]
    pg.on('pageerror',lambda e:errs.append(str(e)))
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200)
    ev=pg.evaluate
    ev("""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();
    const st=chatState();st.uid='me';st.booted=true;st.v2=true;st.profile={username:'me'};
    st.friends=[{user_id:'f1',friendship_id:'x1',username:'dost',display_name:'Rahul',status:'accepted'}];st.incoming=[];st.outgoing=[];
    st.msgs={f1:[{id:1,sender_id:'f1',receiver_id:'me',body:'hello',created_at:new Date().toISOString()},{id:2,sender_id:'me',receiver_id:'f1',body:'hi',created_at:new Date().toISOString()}]};
    st.last={f1:st.msgs.f1[1]};st.unread={f1:1};navGo('__home__');waRender()""")
    pg.wait_for_timeout(300)
    pg.click('#waHome .wa-ib'); print('home menu', ev("[...document.querySelectorAll('#cfPop button')].map(b=>b.textContent.trim())")); pg.screenshot(path='/tmp/m1.png')
    pg.mouse.click(10,400); print('closed', ev("getComputedStyle(document.getElementById('cfPop')).display"))
    pg.click('#waHome .chat-row:has(.mid b:text-is("Rahul"))'); pg.wait_for_timeout(700); print('opened chat', ev("chatState().active"), 'room shown', ev("document.getElementById('chatApp').classList.contains('open-chat')"))
    pg.click('#chatHead button[title=More]'); print('room menu', ev("[...document.querySelectorAll('#cfPop button')].map(b=>b.textContent.trim())")); pg.screenshot(path='/tmp/m2.png')
    ev("cfPopClose();cfChatSettings()"); ev("csSet('wall','dark');csSet('font','l');csSet('enter',0)"); print('set', ev("JSON.stringify(csGet())+' '+document.getElementById('chatApp').dataset.wall"), 'chatKey enter off ok')
    ev("chatCloseSheet();cfContact()"); print('contact', ev("document.getElementById('cfSheet').textContent.replace(/\\s+/g,' ').slice(0,90)")); ev("chatCloseSheet()")
    ev("confirm=()=>true;cfClearChat()"); print('hidden after clear', ev("JSON.parse(localStorage.getItem('daily_chat_prefs')).hid.length"))
    ev("cfSavedOpen();document.getElementById('svIn').value='note 1';cfSavedAdd()"); print('saved', ev("localStorage.getItem('daily_saved_msgs')"), 'sync', ev("'daily_saved_msgs' in stCollect() && 'daily_chat_set' in stCollect()"))
    print(errs); b.close()
