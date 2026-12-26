import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width':420,'height':900}); errs=[]
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://'+__import__('os').path.abspath('public/index.html')+''); await pg.wait_for_timeout(1300)
        await pg.evaluate("document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();navGo('chooser');renderHomeDashboard();hlApply()")
        print('home hidden', await pg.evaluate("['homeChips','homeChat','homeAll','homeDashboard','homeHero'].map(i=>[i,!!(document.getElementById(i)||{}).offsetParent])"))
        await pg.evaluate("document.getElementById('homeAll').open=true"); await pg.wait_for_timeout(300)
        print('cats', await pg.evaluate("document.querySelectorAll('#homeAll .ha-t').length"), await pg.evaluate("document.querySelectorAll('#homeAll .ht-card').length"))
        print('hints tool7 default', await pg.evaluate("(navGo('tool7'),[...document.querySelectorAll('#tool7 .hint:not([id])')].map(e=>!!e.offsetParent))"))
        await pg.evaluate("hintsSet(true)"); print('hints on', await pg.evaluate("[...document.querySelectorAll('#tool7 .hint:not([id])')].map(e=>!!e.offsetParent)"))
        await pg.evaluate("hintsSet(false)")
        await pg.evaluate("navGo('chooser');window.scrollTo(0,0)"); await pg.screenshot(path='/home/claude/h44.png')
        await pg.evaluate("toggleSidebar()"); await pg.wait_for_timeout(400); await pg.screenshot(path='/home/claude/s44.png')
        print('errs', errs); await b.close()
asyncio.run(main())
