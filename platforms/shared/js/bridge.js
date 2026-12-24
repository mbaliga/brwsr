// The door page.js and zappr.js talk through on every platform but Android. It runs first, in the
// world our scripts have to themselves: the page can't see it, and every message carries a secret.
(function () {
  'use strict';
  if (window.BrwsrBridge) return;
  var native = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.brwsr;
  // Qt hands the console to the app. This is our own world's console, which the page can't replace.
  var say = native ? function (m) { native.postMessage(m); } : console.info.bind(console);
  function send(kind) { return function (token, json) { say('brwsr:' + token + ':' + kind + ':' + json); }; }
  Object.defineProperty(window, 'BrwsrBridge', {
    enumerable: false, value: Object.freeze({ survey: send('survey'), zappr: send('zappr'), wall: send('wall'), start: send('start') }),
  });
})();
