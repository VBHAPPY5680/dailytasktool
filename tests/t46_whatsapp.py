import asyncio, os
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width':420,'height':900}); errs=[]
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://'+os.path.abspath('public/index.html')); await pg.wait_for_timeout(1300)
        await pg.evaluate("document.getElementById('loginGate').style.display='none';document.body.classList.remove('gated');ACC.profile={id:'u1',role:'admin',status:'active',allowed_tools:['*']};accApply();showChooser();")
        await pg.wait_for_timeout(300)
        vis = lambda sel: pg.evaluate("s=>[...document.querySelectorAll(s)].filter(e=>e.offsetParent).length", sel)
        print('wa on', await pg.evaluate("waOn()"), '| rows', await vis('#waHome .wa-r'), '| stories', await vis('#waHome .wa-s'), '| hero visible', await vis('#homeHero'), '| dash', await vis('#homeDashboard'))
        print('first row', await pg.evaluate("document.querySelector('#waHome .wa-r').textContent.replace(/\\s+/g,' ').trim()"))
        await pg.evaluate("botSay('Task add ho gaya ✅ bijli bill')"); await pg.wait_for_timeout(200)
        print('preview', await pg.evaluate("document.querySelector('#waHome .wa-r .wa-m p').textContent"))
        await pg.click('#waHome .wa-r'); await pg.wait_for_timeout(400)
        print('assistant open', await vis('#tool23'), '| header', await vis('#tool23 .wa-head'), '| old h2', await vis('#tool23>h2'), '| input', await vis('#aiInput'))
        await pg.fill('#aiInput','task: wa test'); await pg.press('#aiInput','Enter'); await pg.wait_for_timeout(900)
        print('bubbles', await pg.evaluate("[...document.querySelectorAll('#botLog .bot-m')].map(m=>m.className.replace('bot-m ','')+':'+m.textContent.trim().slice(0,30))"))
        await pg.evaluate("showChooser()"); await pg.wait_for_timeout(200)
        print('preview after chat', await pg.evaluate("document.querySelector('#waHome .wa-r .wa-m p').textContent.slice(0,40)"))
        await pg.evaluate("waSet('classic')"); await pg.wait_for_timeout(200)
        print('classic: wa rows', await vis('#waHome .wa-r'), '| hero', await vis('#homeHero'))
        await pg.evaluate("ulSet('hindi'); waSet('wa')"); await pg.wait_for_timeout(300)
        print('hindi', await pg.evaluate("[...document.querySelectorAll('#waHome .wa-m b span')].map(e=>e.textContent)"))
        await pg.evaluate("ulSet('hinglish')")
        print('errs', errs); await b.close()
asyncio.run(main())
