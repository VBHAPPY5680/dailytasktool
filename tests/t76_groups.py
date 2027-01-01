from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':1200,'height':800}); errs=[]
    pg.on('pageerror',lambda e:errs.append(str(e)))
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200)
    ev=pg.evaluate
    ev("""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();
    const st=chatState();st.uid='me';st.booted=true;st.v2=true;st.profile={username:'me'};
    st.friends=[{user_id:'f1',friendship_id:'x1',username:'dost',display_name:'Rahul',status:'accepted'}];st.incoming=[];st.outgoing=[];
    st.msgs={f1:[{id:1,sender_id:'f1',receiver_id:'me',body:'hello',created_at:new Date().toISOString()}]};st.last={f1:st.msgs.f1[0]};st.unread={};
    GS.loaded=true;GS.list=[{id:'g1',name:'Family',member_count:3,last_body:'dinner?',last_at:new Date().toISOString(),last_sender:'Rahul'}];navGo('__home__');waRender()""")
    pg.wait_for_timeout(400)
    print('rows', ev("[...document.querySelectorAll('#waHome .chat-row .mid b')].map(e=>e.textContent.trim())"))
    ev("savedPut([{t:'my note',ts:Date.now()}]);waRender()"); print('saved row', ev("[...document.querySelectorAll('#waHome .chat-row .hint')].map(e=>e.textContent.trim()).slice(0,3)"))
    ev("document.getElementById('cfGroup')&&(document.getElementById('cfGroup').style.display='none')"); pg.click('#waHome .chat-row:has(.mid b:text-is("Rahul"))'); pg.wait_for_timeout(700)
    print('open-chat', ev("document.getElementById('chatApp').classList.contains('open-chat')"), 'side visible', ev("!!document.querySelector('#chatApp .chat-side').offsetParent"), 'main visible', ev("!!document.querySelector('#chatApp .chat-main').offsetParent"))
    pg.click('#chatHead .chat-back'); pg.wait_for_timeout(400); print('back -> home', ev("document.body.classList.contains('on-home')"))
    ev("grpNewOpen()"); print('new group friends', ev("document.querySelectorAll('#cfGrpNew .gp-l input').length")); ev("grpNewClose()")
    ev("grpOpen('g1')"); pg.wait_for_timeout(500); ev("GS.members=[{user_id:'f1',username:'dost',display_name:'Rahul',role:'member'}];GS.msgs=[{id:1,group_id:'g1',sender_id:'f1',body:'dinner?',created_at:new Date().toISOString()},{id:2,group_id:'g1',sender_id:'me',body:'yes',created_at:new Date().toISOString()}];grpRender()")
    print('group bubbles', ev("document.querySelectorAll('#gpMsgs .gp-m').length")); pg.screenshot(path='/tmp/g1.png')
    ev("grpClose()"); print(errs); b.close()
