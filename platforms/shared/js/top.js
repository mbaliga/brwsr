// Runs first thing in the page itself, never in its frames. Tells the app a page has begun, so the
// site's own hiding rules can go in before anything is drawn. Then: closing two fingers on a page that is already at its smallest goes back to the wall. The same
// rule as the Android app's PinchIn: the fingers start at least 120 px apart and close to 72 %.
(function () {
  'use strict';
  if (window.top !== window || window.__brwsrTop) return;
  Object.defineProperty(window, '__brwsrTop', { value: 1 });
  var TOKEN = '__TOKEN__', bridge = window.BrwsrBridge, start = 0;
  bridge.start(TOKEN, '1');
  function gap(ev) { return Math.hypot(ev.touches[0].clientX - ev.touches[1].clientX, ev.touches[0].clientY - ev.touches[1].clientY); }
  var opts = { capture: true, passive: true };
  addEventListener('touchstart', function (ev) {
    var zoom = window.visualViewport ? visualViewport.scale : 1;
    start = ev.touches.length === 2 && zoom <= 1.04 ? gap(ev) : 0;
    if (start < 120) start = 0;
  }, opts);
  addEventListener('touchmove', function (ev) {
    if (!start || ev.touches.length !== 2 || gap(ev) / start > 0.72) return;
    start = 0;
    bridge.wall(TOKEN, '1');
  }, opts);
  addEventListener('touchend', function () { start = 0; }, opts);
  addEventListener('touchcancel', function () { start = 0; }, opts);
})();
