import asyncio, json, datetime
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); ctx = await b.new_context(viewport={'width':1200,'height':900}, permissions=['notifications'])
        pg = await ctx.new_page(); errs=[]
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://'+__import__('os').path.abspath('public/index.html')+''); await pg.wait_for_timeout(1300)
        await pg.evaluate("document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();")
        today = datetime.date.today().isoformat()
        await pg.evaluate("""(t)=>{
          lsSet('skuTools_todos',[{id:1,text:'Bijli bill bharo',done:false,due:t,priority:'high'},{id:2,text:'Doodh lana',done:false,priority:'low'}]);
          lsSet('skuTools_expenses',[{id:1,date:t,category:'Food',amount:120,note:'chai samosa'}]);
          lsSet('skuTools_notes',[{id:1,title:'Bijli meter',text:'reading 4521'}]);
          lsSet('skuTools_contacts',[{id:1,name:'Rahul Sharma',phone:'999'}]);
          lsSet('skuTools_reminders',[{id:1,text:'Doctor visit',time:new Date(Date.now()+3600e3).toISOString()}]);
          lsSet('skuTools_habits',[{id:1,name:'Walk',done:{[t]:true}},{id:2,name:'Read',done:{}}]);
          renderHomeDashboard();}""", today)
        print('widgets', await pg.evaluate("[...document.querySelectorAll('#hmWidgets .hw-c')].map(c=>c.textContent.replace(/\\s+/g,' ').trim())"))
        # global search
        await pg.keyboard.press('Control+k'); await pg.fill('#xsIn','bijli'); await pg.wait_for_timeout(200)
        print('search bijli', await pg.evaluate("[...document.querySelectorAll('#xsRes .xs-g,#xsRes .xs-r')].map(e=>e.textContent.replace(/\\s+/g,' ').trim())"))
        await pg.keyboard.press('ArrowDown'); await pg.keyboard.press('Enter'); await pg.wait_for_timeout(300)
        print('navigated, overlay on?', await pg.evaluate("document.getElementById('xsOv').classList.contains('on')"), await pg.evaluate("document.getElementById('topbarTitle').textContent"))
        await pg.evaluate("xsOpen()"); await pg.fill('#xsIn','period'); print('search period', await pg.evaluate("[...document.querySelectorAll('#xsRes .xs-r')].map(e=>e.textContent.trim())")); await pg.evaluate("xsClose()")
        # period reminder
        start = (datetime.date.today()-datetime.timedelta(days=26)).isoformat()
        await pg.evaluate("""(s)=>{lsSet('skuTools_period',[{id:1,type:'p',start:s}]); localStorage.removeItem('daily_pd_rem_sent'); window.__n=[]; window.dutNotify=async function(t,b,tag){window.__n.push([t,b]);return true;};
          localStorage.setItem('daily_pd_rem',JSON.stringify({on:true,days:3,fert:true,late:true,show:true})); pdRemCheck();}""", start)
        await pg.wait_for_timeout(300)
        print('notif', await pg.evaluate("window.__n"))
        await pg.evaluate("pdRemCheck()"); print('dedupe count', await pg.evaluate("window.__n.length"))
        await pg.evaluate("localStorage.removeItem('daily_pd_rem_sent'); localStorage.setItem('daily_pd_rem',JSON.stringify({on:true,days:3,show:false})); window.__n=[]; pdRemCheck()"); await pg.wait_for_timeout(200)
        print('discreet', await pg.evaluate("window.__n"))
        # hindi
        await pg.evaluate("ulSet('hindi')"); await pg.wait_for_timeout(400)
        print('hindi side', await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-cat .sc-n, #sidebarNav .sidebar-link')].slice(0,9).map(e=>e.textContent.replace(/\\s+/g,' ').trim())"))
        print('hindi home', await pg.evaluate("[...document.querySelectorAll('#homeDashboard .hd-head b, #homeDashboard .hd-lab, #hmWidgets .hw-t')].map(e=>e.textContent.trim()).slice(0,10)"))
        await pg.evaluate("ulSet('english')"); await pg.wait_for_timeout(300)
        print('english', await pg.evaluate("[...document.querySelectorAll('#homeDashboard .hd-head b')].map(e=>e.textContent.trim())"), await pg.evaluate("document.querySelector('.sidebar-link[data-tool=tool32]').textContent.trim()"))
        await pg.evaluate("ulSet('hinglish')"); await pg.wait_for_timeout(300)
        print('back', await pg.evaluate("[...document.querySelectorAll('#homeDashboard .hd-head b')].map(e=>e.textContent.trim())"), await pg.evaluate("document.querySelector('.sidebar-link[data-tool=tool32]').textContent.trim()"))
        # settings sync
        await pg.evaluate("window.currentUser=undefined")
        r = await pg.evaluate("""()=>{ const c=stCollect(); localStorage.setItem('daily_ui_lang','hindi'); localStorage.setItem('daily_sb_fold','{\"work\":true}'); const s=stCollect(); 
           lsSet('daily_settings_sync',{v:1,d:{daily_ui_lang:'english',daily_sb_fold:'{}'}}); stApply(); return [Object.keys(s), localStorage.getItem('daily_ui_lang'), localStorage.getItem('daily_sb_fold')]; }""")
        print('sync', r)
        await pg.evaluate("ulSet('hinglish')")
        await pg.screenshot(path='/home/claude/h42.png')
        print('errs', errs)
        await b.close()
asyncio.run(main())
