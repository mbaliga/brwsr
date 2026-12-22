// Read mode: finds the article on the page and shows only that, as plain type on a dark sheet.
// Injected on demand into the top frame. The page underneath is untouched, so leaving is instant.
// Evaluates to "on" when it opened, or "none" when the page has no article worth showing.
(function () {
  'use strict';
  if (window.__brwsrReader) return window.__brwsrReader.open();

  var KEEP = {
    P: 1, H2: 1, H3: 1, H4: 1, H5: 1, H6: 1, UL: 1, OL: 1, LI: 1, DL: 1, DT: 1, DD: 1, BLOCKQUOTE: 1, PRE: 1, CODE: 1, KBD: 1, SAMP: 1,
    EM: 1, I: 1, STRONG: 1, B: 1, SUP: 1, SUB: 1, S: 1, DEL: 1, INS: 1, MARK: 1, Q: 1, CITE: 1, SMALL: 1, ABBR: 1, TIME: 1, BR: 1, HR: 1,
    A: 1, IMG: 1, FIGURE: 1, FIGCAPTION: 1, TABLE: 1, THEAD: 1, TBODY: 1, TFOOT: 1, TR: 1, TD: 1, TH: 1, CAPTION: 1,
  };
  var DROP = /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE|NAV|ASIDE|FOOTER|FORM|BUTTON|INPUT|SELECT|TEXTAREA|IFRAME|OBJECT|EMBED|VIDEO|AUDIO|CANVAS|SVG|DIALOG|LINK|META)$/i;
  var JUNK = /(^|[\s_-])(ad|ads|advert\w*|sponsor\w*|promo\w*|share|sharing|social|related|recommend\w*|newsletter|subscribe|comments?|sidebar|breadcrumbs?|cookie\w*|consent|popup|modal|toolbar|pagination)([\s_-]|$)/i;

  function text(e) { return (e.textContent || '').replace(/\s+/g, ' ').trim(); }
  function shown(e) { var s = getComputedStyle(e); return s.display !== 'none' && s.visibility !== 'hidden'; }
  function names(e) { return (e.id || '') + ' ' + (typeof e.className === 'string' ? e.className : ''); }
  function junk(e) {
    if (e.hasAttribute('data-brwsr-ui') || e.hasAttribute('data-brwsr-zapped') || e.getAttribute('aria-hidden') === 'true') return true;
    // A long block of prose with an unlucky class name is still the article.
    return JUNK.test(names(e)) && text(e).length < 600;
  }
  function inLinks(e) {
    var n = 0; e.querySelectorAll('a').forEach(function (a) { n += text(a).length; });
    return n;
  }

  // Prose votes for the blocks that hold it: fully for the parent, half for the one above.
  function find() {
    var score = new Map();
    function add(e, n) { if (e && e !== document.body && e !== document.documentElement) score.set(e, (score.get(e) || 0) + n); }
    document.querySelectorAll('p,pre,blockquote,li').forEach(function (p) {
      var t = text(p);
      if (t.length < 60 || p.closest('nav,aside,footer,form,[data-brwsr-ui]') || inLinks(p) > t.length * 0.5 || !shown(p)) return;
      var n = 1 + (t.match(/[,،、，.。]/g) || []).length + Math.min(3, t.length / 100);
      add(p.parentElement, n);
      if (p.parentElement) add(p.parentElement.parentElement, n / 2);
    });
    var best = null, top = 0;
    score.forEach(function (n, e) {
      n *= 1 - Math.min(0.9, inLinks(e) / Math.max(1, text(e).length));
      if (n > top) { top = n; best = e; }
    });
    if (!best) return null;
    // Articles split into sections: step out while the parent holds clearly more prose.
    var wrap = best.closest('article,[itemprop="articleBody"],main,[role="main"]');
    if (wrap && text(wrap).length > text(best).length * 1.15 && inLinks(wrap) < text(wrap).length * 0.4) best = wrap;
    return text(best).length >= 250 ? best : null;
  }

  function abs(u) {
    try { var x = new URL(u, document.baseURI); return /^https?:$/.test(x.protocol) ? x.href : null; } catch (_) { return null; }
  }

  // Rebuilds the article from known tags only. No attribute is copied except a checked link or
  // picture address, so nothing of the page's scripts or styles comes along.
  function rebuild(node, into, title) {
    for (var c = node.firstChild; c; c = c.nextSibling) {
      if (c.nodeType === 3) { into.appendChild(document.createTextNode(c.nodeValue)); continue; }
      if (c.nodeType !== 1 || DROP.test(c.tagName) || junk(c) || !shown(c)) continue;
      var tag = c.tagName === 'H1' ? 'H2' : c.tagName;
      if (tag === 'H2' && text(c) === title) continue;
      if (!KEEP[tag]) { rebuild(c, into, title); if (/^(DIV|SECTION)$/.test(tag)) into.appendChild(document.createTextNode(' ')); continue; }
      var e = document.createElement(tag);
      if (tag === 'IMG') {
        var src = abs(c.currentSrc || c.getAttribute('src') || '') || abs(c.getAttribute('data-src') || '');
        if (!src || (c.naturalWidth > 0 && c.naturalWidth < 80)) continue;
        e.src = src; e.alt = c.alt || ''; e.loading = 'lazy';
      } else if (tag === 'A') {
        var href = abs(c.getAttribute('href') || '');
        if (href) e.href = href;
        rebuild(c, e, title);
      } else {
        rebuild(c, e, title);
        if (tag !== 'BR' && tag !== 'HR' && tag !== 'TD' && tag !== 'TH' && !text(e) && !e.querySelector('img')) continue;
      }
      into.appendChild(e);
    }
  }

  function meta(sel) { var m = document.querySelector(sel); return m ? (m.getAttribute('content') || text(m)).trim() : ''; }

  var CSS = ':host{all:initial}' +
    '.page{box-sizing:border-box;max-width:40rem;margin:0 auto;padding:3.5rem 1.4rem 9rem;color:#E6E1DC;font:400 1.12rem/1.68 Georgia,"Noto Serif",serif;overflow-wrap:break-word}' +
    'h1{font:600 1.75rem/1.24 system-ui,Roboto,sans-serif;color:#F4F0EC;margin:0 0 .5rem;letter-spacing:-.01em}' +
    '.by{font:400 .85rem/1.5 system-ui,Roboto,sans-serif;color:#9C9691;margin:0 0 2.2rem}' +
    'h2,h3,h4,h5,h6{font:600 1.2rem/1.35 system-ui,Roboto,sans-serif;color:#F4F0EC;margin:2.2rem 0 .7rem}' +
    'p{margin:0 0 1.15rem}a{color:#A593FF;text-decoration-thickness:1px;text-underline-offset:.18em}' +
    'img{display:block;max-width:100%;height:auto;margin:1.4rem auto}figure{margin:1.6rem 0}figcaption{font:400 .84rem/1.5 system-ui,Roboto,sans-serif;color:#9C9691}' +
    'blockquote{margin:1.5rem 0;padding:0 0 0 1.1rem;border-left:2px solid #3A3A44;color:#BDB7B1}' +
    'pre{overflow-x:auto;background:#121214;padding:1rem;font:400 .86rem/1.55 ui-monospace,monospace}code,kbd,samp{font:400 .9em ui-monospace,monospace}' +
    'ul,ol{padding-left:1.4rem;margin:0 0 1.15rem}li{margin:.35rem 0}table{display:block;overflow-x:auto;border-collapse:collapse;font-size:.92em}td,th{padding:.4rem .7rem;border-bottom:1px solid #2C2C34;text-align:left}' +
    'hr{border:0;height:1px;background:#2C2C34;margin:2rem 0}';

  var layer = null, scrollWas = '';
  function open() {
    if (layer) return 'on';
    var body = find();
    if (!body) return 'none';
    var title = meta('meta[property="og:title"]') || text(document.querySelector('article h1, main h1, h1') || document.createElement('i')) || document.title;
    layer = document.createElement('div');
    layer.setAttribute('data-brwsr-ui', '');
    layer.setAttribute('data-brwsr-reader', '');
    layer.style.cssText = 'position:fixed;inset:0;z-index:2147483600;overflow-y:auto;background:#0A0809;overscroll-behavior:contain;';
    var root = layer.attachShadow({ mode: 'open' });
    // A constructed sheet, so a page's content policy can't leave the text unstyled.
    try { var s = new CSSStyleSheet(); s.replaceSync(CSS); root.adoptedStyleSheets = [s]; } catch (_) {
      var st = document.createElement('style'); st.textContent = CSS; root.appendChild(st);
    }
    var page = document.createElement('div'); page.className = 'page';
    if (document.documentElement.dir || document.body.dir) page.dir = document.documentElement.dir || document.body.dir;
    var h = document.createElement('h1'); h.textContent = title; page.appendChild(h);
    var by = document.createElement('p'); by.className = 'by';
    var who = meta('meta[name="author"]') || meta('[rel="author"]');
    by.textContent = [who, location.hostname.replace(/^www\./, '')].filter(Boolean).join('  ·  ');
    page.appendChild(by);
    rebuild(body, page, title);
    root.appendChild(page);
    scrollWas = document.documentElement.style.overflow;
    document.documentElement.style.overflow = 'hidden';
    (document.body || document.documentElement).appendChild(layer);
    return 'on';
  }
  function close() {
    if (!layer) return 'off';
    layer.remove(); layer = null;
    document.documentElement.style.overflow = scrollWas;
    return 'off';
  }

  Object.defineProperty(window, '__brwsrReader', { enumerable: false, value: Object.freeze({ open: open, close: close }) });
  return open();
})();
