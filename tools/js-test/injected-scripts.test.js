// Exercises the injected page scripts (page.js, zappr.js, reader.js, desktop.js) in headless
// Chromium: zaps, text zaps on late content, site CSS, GPC, the cosmetic survey, Nakd, Zappr tap/parent/
// zap/search, read mode, refusing cookie banners, pages with a strict content policy, what a hostile
// page can learn, the desktop viewport rewrite, and what the other platforms add (platforms/shared/js).
//
//   cd tools/js-test && npm install && node injected-scripts.test.js

const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const J = path.join(__dirname, '../../app/src/main/assets/js/');
const html = `<!doctype html><html><head><style>body{background:red}</style><link rel=stylesheet href="data:text/css,p{color:blue}"></head><body>
<div class="ad-box"><span>buy</span></div>
<ul id="feed"><li class="post"><b>Sponsored</b> thing</li><li class="post">real news</li><li class="post"><i>Sponsored</i> x</li></ul>
<div class="card c1"><p style="color:green">one</p></div><div class="card c1"><p>two</p></div>
<div class="sc-AbC12x hash"><a href="#" id="target">link</a></div>
</body></html>`;
let ok = 0, bad = 0;
const check = (name, cond) => { cond ? ok++ : bad++; console.log((cond ? 'PASS ' : 'FAIL ') + name); };
(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ hasTouch: true });
  const page = await ctx.newPage();
  const surveyed = [];
  await page.exposeFunction('__survey', (t, j) => surveyed.push([t, JSON.parse(j)]));
  const zmsgs = [];
  await page.exposeFunction('__zappr', (t, j) => zmsgs.push([t, JSON.parse(j)]));
  await page.addInitScript(() => { window.BrwsrBridge = { survey: (t, j) => window.__survey(t, j), zappr: (t, j) => window.__zappr(t, j) }; });
  const rule = { zaps: ['.ad-box'], textZaps: [{ t: 'sponsored', u: 1 }], css: '.card{border:3px solid rgb(1,2,3)}' };
  const cfg = { cosmetic: true, lowly: '[data-x]{display:none!important}\n', globalCss: '', gpc: true };
  const pageJs = fs.readFileSync(J + 'page.js', 'utf8').replace('__CFG__', JSON.stringify(cfg)).replace('__TOKEN__', 'tok');
  // Same text as Scripts.siteRule(): the site's own rule, whichever script happens to run first.
  const siteJs = r => `(function(){var r=${JSON.stringify(r)};if(window.__brwsr&&window.__brwsr.setRule)window.__brwsr.setRule(r);else Object.defineProperty(window,'__brwsrRule',{value:r,configurable:true,enumerable:false});})();`;
  await page.addInitScript(pageJs);
  await page.addInitScript(siteJs(rule));
  await page.route('http://example.test/', r => r.fulfill({ body: html, contentType: 'text/html' }));
  await page.goto('http://example.test/');
  await page.waitForTimeout(300);
  check('zap hides .ad-box', await page.$eval('.ad-box', e => getComputedStyle(e).display) === 'none');
  check('text zap hides li with Sponsored (up 1)', (await page.$$eval('li.post', ls => ls.map(l => getComputedStyle(l).display))).join() === 'none,list-item,none');
  check('site css applied', await page.$eval('.card', e => getComputedStyle(e).borderTopColor) === 'rgb(1, 2, 3)');
  check('GPC exposed', await page.evaluate(() => navigator.globalPrivacyControl === true));
  check('survey sent with token', surveyed.length > 0 && surveyed[0][0] === 'tok' && surveyed[0][1].includes('.ad-box') && surveyed[0][1].includes('#feed'));
  // dynamic content: text zap + survey keep up
  await page.evaluate(() => { const li = document.createElement('li'); li.className = 'post newk'; li.innerHTML = '<b>Sponsored</b> late'; document.getElementById('feed').appendChild(li); });
  await page.waitForTimeout(400);
  check('text zap catches late content', await page.$eval('li.newk', e => getComputedStyle(e).display) === 'none');
  check('survey reports new keys', surveyed.some(s => s[1].includes('.newk')));
  // native pushes cosmetic css
  await page.evaluate(() => window.__brwsr.addCss('.c1{display:none!important}'));
  check('addCss works', await page.$eval('.c1', e => getComputedStyle(e).display) === 'none');
  // live re-apply with nakd
  await page.evaluate(pageJs);
  await page.evaluate(siteJs({ ...rule, nakd: true }));
  await page.waitForTimeout(100);
  check('nakd strips author styles', await page.evaluate(() => document.querySelectorAll('style:not([data-brwsr]),link[rel=stylesheet]').length === 0 && !document.querySelector('p[style]')));
  check('nakd keeps brwsr styles (zaps still hidden)', await page.$eval('.ad-box', e => getComputedStyle(e).display) === 'none');
  await page.evaluate(() => { const s = document.createElement('style'); s.textContent = 'body{color:pink}'; document.head.appendChild(s); });
  await page.waitForTimeout(50);
  check('nakd removes late styles', await page.evaluate(() => document.querySelectorAll('style:not([data-brwsr])').length === 0));

  // ---- Zappr ----
  await page.evaluate(fs.readFileSync(J + 'zappr.js', 'utf8').replace('__TOKEN__', 'tok'));
  await page.$eval('.c1', e => e.style.cssText = ''); await page.evaluate(() => document.querySelectorAll('[data-brwsr="2"]').forEach(s => s.textContent = ''));
  const box = await page.$eval('#target', e => { const r = e.getBoundingClientRect(); return { x: r.x + 3, y: r.y + 3 }; });
  await page.touchscreen.tap(box.x, box.y);
  await page.waitForTimeout(150);
  const sel = zmsgs.filter(m => m[1].type === 'select').pop();
  check('tap selects element', !!sel && sel[1].selector === '#target');
  check('tap did not navigate', page.url() === 'http://example.test/');
  await page.evaluate(() => __brwsrZappr.parent());
  await page.waitForTimeout(100);
  const sel2 = zmsgs.filter(m => m[1].type === 'select').pop()[1].selector;
  check('parent selector skips hashed class & is unique', !sel2.includes('sc-AbC12x') && await page.evaluate(s => document.querySelectorAll(s).length === 1, sel2));
  const zapped = await page.evaluate(() => __brwsrZappr.zap(false));
  check('zap returns selector and hides now', zapped === sel2 && await page.evaluate(s => getComputedStyle(document.querySelector(s)).display === 'none', sel2));
  const sr = JSON.parse(await page.evaluate(() => __brwsrZappr.search('.card', 0)));
  check('css search counts', sr.mode === 'css' && sr.count === 2);
  const tr = JSON.parse(await page.evaluate(() => __brwsrZappr.search('real news', 0)));
  check('text search finds', tr.mode === 'text' && tr.count === 1);
  const zs = JSON.parse(await page.evaluate(() => __brwsrZappr.zapSearch()));
  check('zapSearch returns text rule', zs.type === 'text' && zs.text === 'real news');
  // the same with a mouse, for the desktop builds: hover outlines, a click selects and goes nowhere
  zmsgs.length = 0;
  const box2 = await page.$eval('#target', e => { document.querySelectorAll('[data-brwsr-zapped]').forEach(z => z.removeAttribute('data-brwsr-zapped')); const r = e.getBoundingClientRect(); return { x: r.x + 3, y: r.y + 3 }; });
  await page.mouse.move(box2.x, box2.y);
  check('mouse outlines what is under it', await page.evaluate(() => [...document.querySelectorAll('[data-brwsr-ui]')].some(e => e.style.display === 'block' && /^a#target/.test(e.textContent))));
  await page.mouse.click(box2.x, box2.y);
  await page.waitForTimeout(100);
  check('mouse click selects element once', zmsgs.filter(m => m[1].type === 'select' && m[1].selector === '#target').length === 1);
  check('mouse click did not navigate', page.url() === 'http://example.test/');
  await page.evaluate(() => __brwsrZappr.stop());
  check('stop removes overlay', await page.evaluate(() => [...document.querySelectorAll('[data-brwsr-ui]')].every(e => e.style.display === 'none' || e.parentElement.style.display === 'none')));

  // desktop viewport
  const p2 = await ctx.newPage();
  await p2.addInitScript(fs.readFileSync(J + 'desktop.js', 'utf8'));
  await p2.route('http://d.test/', r => r.fulfill({ body: '<meta name=viewport content="width=device-width"><p>x', contentType: 'text/html' }));
  await p2.goto('http://d.test/'); await p2.waitForTimeout(100);
  check('desktop rewrites viewport', await p2.$eval('meta[name=viewport]', m => m.content) === 'width=1280');
  const open = async (url, body, headers = {}, scripts = [pageJs]) => {
    const p = await ctx.newPage();
    await p.addInitScript(() => { window.BrwsrBridge = { survey: () => {}, zappr: () => {} }; });
    for (const s of scripts) await p.addInitScript(s);
    await p.route(url, r => r.fulfill({ body, contentType: 'text/html', headers }));
    await p.goto(url); await p.waitForTimeout(250);
    return p;
  };

  // per-site look: colours and case, with the site script running first
  const p3 = await open('http://look.test/', '<div class=w style="background-color:rgb(9,9,9)"><p>Some Text</p><a href=#>Link</a></div>', {},
    [siteJs({ bg: '#112233', fg: '#ddeeff', link: '#ff8800', textCase: 'uppercase' }), pageJs]);
  check('look: page colour', await p3.$eval('body', e => getComputedStyle(e).backgroundColor) === 'rgb(17, 34, 51)');
  check('look: wrappers let it through', await p3.$eval('.w', e => getComputedStyle(e).backgroundColor) === 'rgba(0, 0, 0, 0)');
  check('look: text and link colours', await p3.$eval('p', e => getComputedStyle(e).color) === 'rgb(221, 238, 255)' && await p3.$eval('a', e => getComputedStyle(e).color) === 'rgb(255, 136, 0)');
  check('look: case', await p3.$eval('p', e => getComputedStyle(e).textTransform) === 'uppercase');

  // a strict content policy blocks inline <style>; zaps must hold anyway
  const p4 = await open('http://csp.test/', '<div class="ad-box">ad</div><p>text</p>', { 'content-security-policy': "default-src 'self'; style-src 'self'" }, [pageJs, siteJs(rule)]);
  check('strict content policy: zap still hides', await p4.$eval('.ad-box', e => getComputedStyle(e).display) === 'none');
  await p4.evaluate(() => window.__brwsr.addCss('p{display:none!important}'));
  check('strict content policy: pushed css applies', await p4.$eval('p', e => getComputedStyle(e).display) === 'none');

  // a hostile page: it may not swap our entry point, catch the token, or see another site's rule
  const p5 = await open('http://evil.test/', `<script>
    window.stolen = [];
    window.BrwsrBridge = { survey: t => stolen.push(t), zappr: t => stolen.push(t) };
    try { window.__brwsr = { apply: c => stolen.push(c) }; } catch (e) {}
    try { window.__brwsr.apply = c => stolen.push(c); } catch (e) {}
    Object.defineProperty(Object.prototype, 'example.test', { get() { stolen.push(this); return undefined; } });
  </script><div id="a" class="b">x</div>`);
  await p5.evaluate(pageJs); await p5.waitForTimeout(200);
  check('hostile page catches no token and no settings', await p5.evaluate(() => stolen.length === 0));

  // cookie banners: press the refusal, never the accept, and thaw the page
  const banner = `<style>body{overflow:hidden}</style><div id="onetrust-banner-sdk" style="display:none">
    <button id="onetrust-accept-btn-handler" onclick="window.said='yes'">Accept</button>
    <button id="onetrust-reject-all-handler" onclick="window.said='no'">Reject</button></div><p>x</p>`;
  const p6 = await open('http://banner.test/', banner); await p6.waitForTimeout(700);
  check('cookie banner is refused', await p6.evaluate(() => window.said) === 'no');
  check('page scrolls again', await p6.$eval('body', e => getComputedStyle(e).overflowY) === 'auto');
  const p7 = await open('http://banner2.test/', banner, {}, [pageJs, siteJs({ adblockOff: true })]); await p7.waitForTimeout(500);
  check('left alone where blocking is off', await p7.evaluate(() => window.said === undefined));
  const p8 = await open('http://banner3.test/', '<div class="cookie-banner"><button onclick="window.said=1">OK, accept all</button></div>'); await p8.waitForTimeout(500);
  check('an accept-only banner is never pressed', await p8.evaluate(() => window.said === undefined));

  // read mode
  const readerJs = fs.readFileSync(J + 'reader.js', 'utf8');
  const para = 'The committee met on Tuesday, and after a long debate it agreed, by a narrow vote, to publish the report in full. ';
  const p9 = await open('http://read.test/', `<title>Site | Story</title><nav><a href=/a>Home</a> <a href=/b>World</a></nav>
    <main><h1>The report</h1><div class="body"><p>${para.repeat(2)}</p><p>${para}<a href="/more" onclick="x()">Read more</a><script>var x=1</script></p>
    <div class="ad-slot">Buy now</div><p onclick="evil()" style="color:red">${para.repeat(2)}</p><a href="javascript:evil()">bad</a></div></main>
    <aside><p>${para.repeat(3)}</p></aside><footer>Footer words</footer>`, { 'content-security-policy': "style-src 'none'" });
  check('read mode opens on an article', await p9.evaluate(readerJs) === 'on');
  const art = await p9.evaluate(() => { const r = document.querySelector('[data-brwsr-reader]').shadowRoot; return { text: r.textContent, html: r.innerHTML, title: r.querySelector('h1').textContent, size: getComputedStyle(r.querySelector('h1')).fontSize, link: r.querySelector('a').href }; });
  check('read mode keeps the prose and the title', art.title === 'The report' && (art.text.match(/committee/g) || []).length === 5);
  check('read mode drops ads, menus and footers', !/Buy now|World|Footer words/.test(art.text));
  check('read mode carries no scripts, handlers or script links', !/onclick|<script|javascript:|style=/.test(art.html) && art.link === 'http://read.test/more');
  check('read mode is styled under a strict policy', art.size === '28px');
  check('read mode closes cleanly', await p9.evaluate(() => { __brwsrReader.close(); return !document.querySelector('[data-brwsr-reader]') && document.documentElement.style.overflow === ''; }));
  check('read mode reopens', await p9.evaluate(readerJs) === 'on');
  const p10 = await open('http://noread.test/', '<h1>Search</h1><input><ul><li><a href=#>one</a></li><li><a href=#>two</a></li></ul>');
  check('read mode declines a page with no article', await p10.evaluate(readerJs) === 'none' && await p10.evaluate(() => !document.querySelector('[data-brwsr-reader]')));

  // ---- scripts for the platforms other than Android ----
  const S = path.join(__dirname, '../../platforms/shared/js/');
  const said = [];
  const p11 = await ctx.newPage();
  p11.on('console', m => said.push(m.text()));
  await p11.addInitScript(fs.readFileSync(S + 'bridge.js', 'utf8'));
  await p11.addInitScript(pageJs);
  await p11.addInitScript(fs.readFileSync(S + 'top.js', 'utf8').replace('__TOKEN__', 'tok'));
  await p11.addInitScript(fs.readFileSync(S + 'world.js', 'utf8').replace('__GPC__', 'true'));
  // "sandbox" makes storage throw, as an engine that refuses cookies does.
  await p11.route('http://nostore.test/', r => r.fulfill({ body: '<p class="q">x</p>', contentType: 'text/html', headers: { 'content-security-policy': 'sandbox allow-scripts' } }));
  await p11.goto('http://nostore.test/'); await p11.waitForTimeout(250);
  check('a page says hello once, before anything else', said.findIndex(m => m === 'brwsr:tok:start:1') === 0 && said.filter(m => m.includes(':start:')).length === 1);
  check('bridge speaks through the console', said.some(m => m.startsWith('brwsr:tok:survey:') && m.includes('.q')));
  check('storage that throws is replaced by one that forgets', await p11.evaluate(() => {
    localStorage.setItem('a', 1); localStorage.b = 'two';
    const r = [localStorage.getItem('a'), localStorage.b, localStorage.length, Object.keys(localStorage).join(), localStorage.getItem('zz'), 'a' in localStorage, localStorage instanceof Storage];
    delete localStorage.a; r.push(localStorage.length); sessionStorage.clear(); r.push(sessionStorage.length);
    return JSON.stringify(r) === JSON.stringify(['1', 'two', 2, 'a,b', null, true, true, 1, 0]);
  }));
  const pinch = (from, to) => p11.evaluate(([from, to]) => {
    const t = (type, d) => { const mk = (i, x) => new Touch({ identifier: i, target: document.body, clientX: x, clientY: 50 }); const ts = [mk(1, 200 - d / 2), mk(2, 200 + d / 2)]; dispatchEvent(new TouchEvent(type, { touches: ts, bubbles: true })); };
    t('touchstart', from); t('touchmove', (from + to) / 2); t('touchmove', to); t('touchmove', to - 5);
  }, [from, to]);
  await pinch(300, 280); await pinch(300, 500); await pinch(80, 20);
  check('a nudge, a spread and a tiny pinch stay on the page', !said.some(m => m.includes(':wall:')));
  await pinch(300, 150);
  check('a pinch goes to the wall once', said.filter(m => m === 'brwsr:tok:wall:1').length === 1);
  const p12 = await ctx.newPage();
  await p12.addInitScript(fs.readFileSync(S + 'world.js', 'utf8').replace('__GPC__', 'true'));
  await p12.route('http://store.test/', r => r.fulfill({ body: '<p>x', contentType: 'text/html' }));
  await p12.goto('http://store.test/');
  check('storage that works is left alone, and GPC reads true', await p12.evaluate(() => Object.prototype.toString.call(localStorage) === '[object Storage]' && !('map' in localStorage) && navigator.globalPrivacyControl === true));

  console.log(`\n${ok} passed, ${bad} failed`);
  await b.close();
  process.exit(bad ? 1 : 0);
})();
