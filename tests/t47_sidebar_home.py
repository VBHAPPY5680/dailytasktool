import asyncio, os
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width':1300,'height':900}); errs=[]
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://'+os.path.abspath('public/index.html')); await pg.wait_for_timeout(1300)
        await pg.evaluate("document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();showChooser();")
        await pg.wait_for_timeout(300)
        vis = lambda sel: pg.evaluate("s=>[...document.querySelectorAll(s)].filter(e=>e.offsetParent).length", sel)
        print('WA home rows', await pg.evaluate("[...document.querySelectorAll('#waHome .wa-r .wa-m b span')].map(e=>e.textContent)"), '| stories', await vis('#waHome .wa-s'), '| wa buttons', await vis('#waHome .wa-top button'), '| topbar search', await vis('.topbar-icon-btn[title^=Search]'))
        print('sidebar open: parent', await vis('#sbModsHdr'), 'cats', await vis('#sidebarNav .sidebar-cat'), 'tool links', await vis('#sidebarNav .sidebar-link[data-tool^=tool]'), '| top links', await pg.evaluate("[...document.querySelectorAll('#sidebarNav .sidebar-link:not([data-tool^=tool])')].filter(e=>e.offsetParent).map(e=>e.textContent.trim())"), '| count', await pg.evaluate("document.getElementById('sbModsCnt').textContent"))
        await pg.evaluate("sbModsToggle()")
        print('closed: cats', await vis('#sidebarNav .sidebar-cat'), 'tool links', await vis('#sidebarNav .sidebar-link[data-tool^=tool]'), 'top links', await vis('#sidebarNav .sidebar-link:not([data-tool^=tool])'))
        await pg.evaluate("document.getElementById('sidebarSearch').value='period';filterSidebarNav()"); print('search while closed: tool links', await vis('#sidebarNav .sidebar-link[data-tool^=tool]'))
        await pg.evaluate("document.getElementById('sidebarSearch').value='';filterSidebarNav()"); await pg.evaluate("filterSidebarNav(); navGo('tool7')"); print('after navGo closed?', await pg.evaluate("sbModsClosed()"), 'links', await vis('#sidebarNav .sidebar-link[data-tool^=tool]'))
        await pg.evaluate("waSet('classic'); showChooser()"); await pg.wait_for_timeout(300)
        print('classic: homeMy', await vis('#homeMy'), 'homeAll', await vis('#homeAll'), 'homeBot', await vis('#homeBot'), 'topbar search', await vis('.topbar-icon-btn[title^=Search]'))
        await pg.evaluate("waSet('wa')"); print('errs', errs); await b.close()
asyncio.run(main())
