import asyncio, json
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={'width':1200,'height':900})
        errs=[]
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://'+__import__('os').path.abspath('public/index.html')+'')
        await pg.wait_for_timeout(1200)
        await pg.evaluate("""()=>{document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');
          ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']}; accApply();}""")
        r = await pg.evaluate("""()=>({cats:[...document.querySelectorAll('#sidebarNav .sidebar-cat')].map(c=>[c.dataset.cat,c.style.display,c.querySelector('.sc-c').textContent,sbCatLinks(c).length]),
          vis:[...document.querySelectorAll('#sidebarNav .sidebar-link')].filter(a=>a.offsetParent).length,
          allTools:[...document.querySelectorAll('#sidebarNav .sidebar-link[data-tool^=tool]')].map(a=>a.dataset.tool).sort().join(','),
          groups:ACC_GROUPS.length, accAll:accAll().length})""")
        print(json.dumps(r))
        # collapse
        await pg.evaluate("sbToggleCat('work')")
        v1 = await pg.evaluate("[...document.querySelectorAll('.sidebar-link[data-tool=tool1],.sidebar-link[data-tool=tool6]')].map(a=>!!a.offsetParent)")
        await pg.evaluate("sbToggleCat('work')")
        v2 = await pg.evaluate("[...document.querySelectorAll('.sidebar-link[data-tool=tool1]')].map(a=>!!a.offsetParent)")
        print('collapsed',v1,'reopened',v2)
        # search
        await pg.evaluate("sbFoldAll(true)")
        await pg.evaluate("document.getElementById('sidebarSearch').value='period';filterSidebarNav()")
        s = await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-link')].filter(a=>a.offsetParent).map(a=>a.dataset.tool)")
        sc = await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-cat')].filter(a=>a.offsetParent).map(a=>a.dataset.cat)")
        print('search period',s,sc)
        await pg.evaluate("document.getElementById('sidebarSearch').value='';filterSidebarNav()")
        await pg.evaluate("filterSidebarNav()")
        # navigate opens category
        await pg.evaluate("sbFoldAll(true)")
        await pg.evaluate("navGo('tool29')")
        print('active open', await pg.evaluate("[...document.querySelectorAll('.sidebar-link[data-tool=tool29]')].map(a=>[!!a.offsetParent,a.classList.contains('active')])"))
        # restricted user
        await pg.evaluate("ACC.profile={id:'u2',role:'user',status:'active',allowed_tools:['tool7','tool8']}; accApply();")
        print('restricted', await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-cat')].filter(a=>a.offsetParent).map(a=>a.dataset.cat+':'+a.querySelector('.sc-c').textContent)"))
        # arrange card
        await pg.evaluate("ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']}; accApply(); sbArrRender()")
        print('arr', (await pg.evaluate("document.getElementById('sbArr').textContent.slice(0,160)")))
        await pg.evaluate("sbMove('c','money',-1)")
        print('order', await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-cat')].map(c=>c.dataset.cat).slice(0,4)"))
        await pg.evaluate("sbReset=function(){localStorage.removeItem('daily_sb_order')}; sbReset()")
        await pg.screenshot(path='/home/claude/sb41.png')
        print('errs',errs)
        await b.close()
asyncio.run(main())
