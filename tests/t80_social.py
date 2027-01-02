from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport={'width':1000,'height':800}); errs=[]
    pg.on('pageerror',lambda e:errs.append(str(e)))
    pg.goto('file:///home/claude/dailytasktool/public/index.html'); pg.wait_for_timeout(1200)
    ev=pg.evaluate
    ev("""currentUser={id:'me',email:'me@x.com'};document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'me',role:'admin',status:'active',allowed_tools:['*']};accApply();
    const st=chatState();st.uid='me';st.booted=true;st.v2=true;st.exp=true;st.profile={username:'me'};
    st.friends=[{user_id:'f1',friendship_id:'x1',username:'dost',display_name:'Rahul',status:'accepted'}];st.incoming=[];st.outgoing=[];
    st.msgs={f1:[{id:1,sender_id:'f1',receiver_id:'me',body:'😂',created_at:new Date().toISOString()},{id:2,sender_id:'f1',receiver_id:'me',body:'see https://www.example.com/x',created_at:new Date().toISOString()},{id:3,sender_id:'f1',receiver_id:'me',body:'old',created_at:new Date().toISOString(),expires_at:new Date(Date.now()-1000).toISOString()}]};st.last={f1:st.msgs.f1[0]};st.unread={};
    STS.loaded=true;STS.list=[{id:1,user_id:'f1',body:'hello status',bg:'#7c3aed',created_at:new Date().toISOString()}];
    SEEN.f1=new Date(Date.now()-3600000).toISOString();navGo('__home__');waRender()""")
    pg.wait_for_timeout(400)
    print('strip circles', ev("document.querySelectorAll('#waHome .st-c').length"))
    ev("stView('f1')"); print('status body', ev("document.querySelector('#stOv .st-body').textContent")); ev("stClose()")
    ev("window._cfFromHome=true;st=chatState();st.active='f1';chatOpen&&0;navGo('tool30')"); pg.wait_for_timeout(600)
    ev("chatState().active='f1';chatRenderHead();chatRenderMsgs()")
    print('bigem', ev("document.querySelectorAll('.big-em').length"), 'card', ev("document.querySelectorAll('.lnk-card').length"), 'expired hidden', ev("!document.getElementById('chatMsgs').textContent.includes('old')"))
    print('head', ev("document.getElementById('chatHead').textContent.trim()"))
    ev("cfRoomMenu({currentTarget:document.getElementById('chatHead')})"); print('menu', ev("[...document.querySelectorAll('#cfPop button')].map(b=>b.textContent.trim()).filter(t=>/Block|Report|Gayab/.test(t))"))
    ev("disSet('f1',86400)"); print('dis', ev("disSecs('f1')"), 'exp', ev("!!disExp('f1')"))
    BL=ev("BL.ids.push('f1');chatBlocked('f1')"); print('blocked', BL)
    ev("GS.members=[{user_id:'me',role:'admin',username:'me'},{user_id:'f1',role:'member',username:'dost'}];GS.cur={id:'g1',name:'G'};grpMembers()"); print('admin btns', ev("document.querySelectorAll('#cfSheet .gp-r button').length"))
    ev("chatStickers()"); print('stickers', ev("document.querySelectorAll('#chatEmoji .stk').length"))
    print('errs', errs); b.close()
