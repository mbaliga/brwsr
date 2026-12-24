// brwsr page script — runs at document start in every frame (and is re-run live when the
// user changes a rule). Idempotent: a second run just re-applies the new config.
// The CFG and TOKEN placeholders below are filled in natively (page-independent switches; bridge
// secret). CFG never names a site: this script runs inside every page, and a page must not be able
// to learn which other sites have rules. A site's own rule arrives separately, on that site only.
(function () {
  'use strict';
  var CFG = __CFG__;
  var TOKEN = '__TOKEN__';
  if (window.__brwsr && window.__brwsr.apply) { window.__brwsr.apply(CFG); return; }
  // Taken before any page script runs, so a page that swaps the global can't catch the token.
  var bridge = window.BrwsrBridge;

  var host = (location.hostname || '').toLowerCase().replace(/^www\./, '');
  var top = window.top === window;
  var cfg = CFG;
  var styleEl = null, extraEl = null, nakdObserver = null, textObserver = null, surveyObserver = null;
  var extraCss = ''; // generic + site cosmetic CSS pushed by native for this page
  var sent = Object.create(null);
  var pendingKeys = [];
  var surveyTimer = 0;

  var EMPTY = Object.create(null);
  var rule0 = EMPTY;
  // The site script may run before or after this one; if it came first, it left its rule here.
  if (window.__brwsrRule) { rule0 = window.__brwsrRule; try { delete window.__brwsrRule; } catch (_) {} }
  function siteRule() { return rule0 || EMPTY; }

  function hide(sel) { return sel + '{display:none!important}\n'; }

  function inBody(list) { return list.split(',').map(function (x) { return 'body ' + x; }).join(','); }

  function buildCss(rule) {
    var out = '';
    if (cfg.cosmetic && !rule.adblockOff && cfg.lowly) out += cfg.lowly;
    (rule.zaps || []).forEach(function (z) { out += hide(z); });
    out += '[data-brwsr-zapped]{display:none!important}\n';
    if (rule.dark) {
      out += 'html{filter:invert(1) hue-rotate(180deg)!important;background:#fff!important}\n' +
        'img,video,picture,canvas,iframe,embed,object,svg image,[style*="background-image"]{filter:invert(1) hue-rotate(180deg)!important}\n';
    }
    if (rule.hideImages) out += 'img,picture,video,[style*="background-image"]{visibility:hidden!important}\n';
    if (rule.font) out += '*:not(code):not(pre):not(kbd):not(samp):not([class*="icon"]):not(i){font-family:' + rule.font + '!important}\n';
    if (rule.textCase) out += 'body *:not(code):not(pre):not(kbd):not(input):not(textarea):not(i):not([class*="icon"]){text-transform:' + rule.textCase + '!important}\n';
    if (rule.bg) {
      // Spelled out rather than with :is(), which the engine on Ubuntu Touch is a version too old for.
      out += 'html,body{background:' + rule.bg + '!important}\n' +
        inBody('div,section,main,article,aside,header,footer,ul,ol,li,dl,dt,dd,table,tbody,thead,tr,td,th,form,fieldset,p,h1,h2,h3,h4,h5,h6,blockquote,figure') +
        '{background-color:transparent!important}\n' +
        // Things that open over the page stay solid, or their text would mix with what is under them.
        inBody('nav,dialog,[role="dialog"],[role="menu"],[role="listbox"],select,option,input,textarea') +
        '{background-color:' + rule.bg + '!important}\n';
    }
    if (rule.fg) out += 'body,body *:not(a):not(a *):not(svg):not(svg *){color:' + rule.fg + '!important}\n';
    if (rule.link) out += 'a,a *:not(svg):not(svg *){color:' + rule.link + '!important}\n';
    if (rule.unstick) out += 'html,body{overflow:auto!important;position:static!important}\n';
    if (cfg.globalCss) out += cfg.globalCss + '\n';
    if (rule.css) out += rule.css + '\n';
    return out;
  }

  function root() { return document.documentElement || document; }

  function ensureStyle() {
    if (!styleEl) {
      styleEl = document.createElement('style');
      styleEl.setAttribute('data-brwsr', '1');
      extraEl = document.createElement('style');
      extraEl.setAttribute('data-brwsr', '2');
    }
    var r = document.documentElement;
    if (!r) return;
    // Keep our styles last so they win ties, and re-attach if a framework wipes <head>.
    var parent = document.head || r;
    if (styleEl.parentNode !== parent) parent.appendChild(styleEl);
    if (extraEl.parentNode !== parent) parent.appendChild(extraEl);
  }

  // A page whose content policy forbids inline styles leaves our <style> without a sheet. The same
  // text then goes in as a constructed sheet, which that policy does not cover.
  var sheets = [null, null];
  function put(el, slot, css) {
    el.textContent = css;
    if (el.sheet || !el.isConnected || !css) {
      if (sheets[slot]) sheets[slot].replaceSync('');
      return;
    }
    try {
      if (!sheets[slot]) sheets[slot] = new CSSStyleSheet();
      sheets[slot].replaceSync(css);
      if (document.adoptedStyleSheets.indexOf(sheets[slot]) < 0) {
        document.adoptedStyleSheets = document.adoptedStyleSheets.concat(sheets[slot]);
      }
    } catch (_) {}
  }

  // ---- text zaps: "hide anything that says X" -------------------------------------------
  function applyTextZaps(rule, scope) {
    var tz = rule.textZaps || [];
    if (!tz.length || !document.body) return;
    var needles = tz.map(function (t) { return { t: t.t.toLowerCase(), u: t.u | 0 }; });
    var w = document.createTreeWalker(scope || document.body, NodeFilter.SHOW_TEXT, null);
    var n;
    while ((n = w.nextNode())) {
      var v = n.nodeValue;
      if (!v || v.length < 2) continue;
      var lv = v.toLowerCase();
      for (var i = 0; i < needles.length; i++) {
        if (lv.indexOf(needles[i].t) < 0) continue;
        var el = n.parentElement;
        for (var k = 0; k < needles[i].u && el && el.parentElement && el.parentElement !== document.body; k++) el = el.parentElement;
        if (el && el !== document.body && el !== document.documentElement) el.setAttribute('data-brwsr-zapped', '');
      }
    }
  }

  // ---- unstick: pinned headers, nag bars, scroll locks ------------------------------------
  function unstick(scope) {
    if (!document.body) return;
    var els = (scope || document.body).querySelectorAll('*');
    for (var i = 0; i < els.length && i < 6000; i++) {
      var e = els[i];
      var p = getComputedStyle(e).position;
      if (p === 'fixed' || p === 'sticky') e.style.setProperty('position', p === 'fixed' ? 'absolute' : 'static', 'important');
    }
  }

  // ---- Nakd: strip every author stylesheet --------------------------------------------------
  var NAKD_BASE = 'img,video,iframe,svg,canvas,table{max-width:100%!important;height:auto}\n' +
    'pre{white-space:pre-wrap}\n';
  function strip(scope) {
    var list = (scope && scope.querySelectorAll ? scope : document).querySelectorAll('link[rel~="stylesheet" i],style:not([data-brwsr]),[style]');
    for (var i = 0; i < list.length; i++) {
      var e = list[i];
      if (e.tagName === 'LINK' || e.tagName === 'STYLE') e.remove();
      else if (!e.hasAttribute('data-brwsr-zapped') && !e.hasAttribute('data-brwsr-ui')) e.removeAttribute('style');
    }
    try { document.adoptedStyleSheets = document.adoptedStyleSheets.filter(function (x) { return sheets.indexOf(x) >= 0; }); } catch (_) {}
  }
  function nakd(on) {
    if (!on) { if (nakdObserver) { nakdObserver.disconnect(); nakdObserver = null; } return; }
    strip();
    if (nakdObserver) return;
    nakdObserver = new MutationObserver(function (muts) {
      for (var i = 0; i < muts.length; i++) {
        var m = muts[i];
        if (m.type === 'attributes') { if (m.target.removeAttribute && !m.target.hasAttribute('data-brwsr-zapped') && !m.target.hasAttribute('data-brwsr-ui')) m.target.removeAttribute('style'); continue; }
        for (var j = 0; j < m.addedNodes.length; j++) {
          var a = m.addedNodes[j];
          if (a.nodeType !== 1 || a.hasAttribute('data-brwsr-ui')) continue;
          if ((a.tagName === 'LINK' && /stylesheet/i.test(a.rel)) || (a.tagName === 'STYLE' && !a.hasAttribute('data-brwsr'))) a.remove();
          else strip(a);
        }
      }
    });
    nakdObserver.observe(root(), { childList: true, subtree: true, attributes: true, attributeFilter: ['style'] });
  }

  // ---- generic cosmetic survey: report the page's classes/ids, receive matching rules ----
  function collect(scope) {
    if (!top || !cfg.cosmetic || siteRule().adblockOff || !bridge) return;
    var nodes = (scope || document).querySelectorAll('[id],[class]');
    for (var i = 0; i < nodes.length && i < 4000; i++) {
      var e = nodes[i];
      if (e.id) { var k = '#' + e.id; if (!sent[k]) { sent[k] = 1; pendingKeys.push(k); } }
      var cl = e.classList;
      if (cl) for (var j = 0; j < cl.length; j++) { var c = '.' + cl[j]; if (!sent[c]) { sent[c] = 1; pendingKeys.push(c); } }
    }
    if (pendingKeys.length && !surveyTimer) surveyTimer = setTimeout(flushSurvey, 60);
  }
  function flushSurvey() {
    surveyTimer = 0;
    if (!pendingKeys.length) return;
    var keys = pendingKeys; pendingKeys = [];
    try { bridge.survey(TOKEN, JSON.stringify(keys)); } catch (_) {}
  }

  // ---- cookie banners: say no ---------------------------------------------------------------
  // Hiding a banner answers nothing and can leave the page locked behind it. Where the banner is
  // one of the common ones, press its own "reject" button. Only ever a refusal: nothing here
  // matches an accept, a settings page, or a button found by its words.
  var REFUSE = [
    '#onetrust-reject-all-handler', '.ot-pc-refuse-all-handler',
    '#CybotCookiebotDialogBodyButtonDecline', '#CybotCookiebotDialogBodyLevelButtonLevelOptinDeclineAll',
    '#didomi-notice-disagree-button', '.didomi-continue-without-agreeing',
    '.fc-cta-do-not-consent', '#truste-consent-required',
    '.cky-btn-reject', '.cmplz-btn.cmplz-deny', '.osano-cm-denyAll', '.iubenda-cs-reject-btn',
    '.klaro .cm-btn-decline', '#tarteaucitronAllDenied2', '.cc-window .cc-deny',
    '#axeptio_btn_dismiss', '.t-declineButton', '.moove-gdpr-infobar-reject-btn',
    '#cookiescript_reject', '#shopify-pc__banner__btn-decline', '.sp_choice_type_13',
  ];
  // Banners that keep their button in a shadow root: [host, button inside].
  var REFUSE_SHADOW = [['#usercentrics-root', '[data-testid="uc-deny-all-button"]'], ['#usercentrics-cmp-ui', '#deny']];
  var refused = false, refuseTries = 0;
  function refuseCookies() {
    if (refused || !cfg.cosmetic || siteRule().adblockOff || refuseTries > 60) return;
    refuseTries++;
    var b = null, i;
    for (i = 0; i < REFUSE.length && !b; i++) b = document.querySelector(REFUSE[i]);
    for (i = 0; i < REFUSE_SHADOW.length && !b; i++) {
      var h = document.querySelector(REFUSE_SHADOW[i][0]);
      if (h && h.shadowRoot) b = h.shadowRoot.querySelector(REFUSE_SHADOW[i][1]);
    }
    if (!b) return;
    refused = true;
    // The banner's own script may still be attaching its handler.
    setTimeout(function () {
      try { b.click(); } catch (_) {}
      setTimeout(unlockScroll, 400);
    }, 150);
  }
  // Some banners freeze the page and count on their own close button to thaw it.
  function unlockScroll() {
    [document.documentElement, document.body].forEach(function (e) {
      if (e && getComputedStyle(e).overflowY === 'hidden') e.style.setProperty('overflow-y', 'auto', 'important');
    });
  }

  var mutTimer = 0, mutScopes = [];
  function onMutations(muts) {
    for (var i = 0; i < muts.length; i++) {
      var added = muts[i].addedNodes;
      for (var j = 0; j < added.length; j++) if (added[j].nodeType === 1) mutScopes.push(added[j]);
    }
    if (mutScopes.length && !mutTimer) mutTimer = setTimeout(function () {
      mutTimer = 0;
      var scopes = mutScopes.splice(0, mutScopes.length);
      var rule = siteRule();
      ensureStyle();
      for (var k = 0; k < scopes.length && k < 300; k++) {
        var s = scopes[k];
        if (!s.isConnected) continue;
        collect(s);
        if (s.id || s.className) collect(s.parentNode || document);
        applyTextZaps(rule, s);
        if (rule.unstick) unstick(s);
      }
      refuseCookies();
    }, 120);
  }

  function apply(next) {
    cfg = next || cfg;
    var rule = siteRule();
    ensureStyle();
    if (styleEl) put(styleEl, 0, buildCss(rule));
    nakd(!!rule.nakd);
    if (rule.nakd) { var b = document.querySelector('style[data-brwsr="3"]'); if (!b) { b = document.createElement('style'); b.setAttribute('data-brwsr', '3'); (document.head || root()).appendChild(b); } b.textContent = NAKD_BASE; }
    if (document.body) {
      applyTextZaps(rule);
      if (rule.unstick) unstick();
    }
    if (cfg.gpc) {
      try { Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: function () { return true; }, configurable: true }); } catch (_) {}
    }
  }

  function boot() {
    apply();
    collect();
    refuseCookies();
    if (!surveyObserver) {
      surveyObserver = new MutationObserver(onMutations);
      surveyObserver.observe(root(), { childList: true, subtree: true });
    }
  }

  Object.defineProperty(window, '__brwsr', {
    enumerable: false, writable: false, configurable: false,
    value: Object.freeze({
      apply: apply,
      // This site's own rule, from the script that only runs on this site.
      setRule: function (r) { rule0 = r || EMPTY; apply(); },
      // Native pushes cosmetic CSS (site-specific + surveyed generics) for this page.
      addCss: function (css) { extraCss += css; ensureStyle(); if (extraEl) put(extraEl, 1, extraCss); },
      host: function () { return host; },
    }),
  });

  apply();
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot, { once: true });
  else boot();
})();
