// The one script that runs in the page's own world, because it changes what the page sees:
//  - Global Privacy Control reads true.
//  - Where the engine refuses a site its cookies it refuses local storage with them, and merely
//    touching window.localStorage then throws, which stops many pages dead. They get a storage that
//    works and is forgotten with the page.
// It holds nothing about brwsr or the user.
(function () {
  'use strict';
  if (__GPC__) {
    try { Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: function () { return true; }, configurable: true, enumerable: true }); } catch (_) {}
  }
  function memory() {
    var data = new Map();
    var api = {
      getItem: function (k) { k = String(k); return data.has(k) ? data.get(k) : null; },
      setItem: function (k, v) { data.set(String(k), String(v)); },
      removeItem: function (k) { data.delete(String(k)); },
      clear: function () { data.clear(); },
      key: function (i) { var k = Array.from(data.keys())[i]; return k === undefined ? null : k; },
    };
    return new Proxy(Object.create(typeof Storage === 'function' ? Storage.prototype : null), {
      get: function (_, k) { return k === 'length' ? data.size : api[k] || (data.has(k) ? data.get(k) : undefined); },
      set: function (_, k, v) { data.set(String(k), String(v)); return true; },
      has: function (_, k) { return k === 'length' || k in api || data.has(k); },
      deleteProperty: function (_, k) { data.delete(k); return true; },
      ownKeys: function () { return Array.from(data.keys()); },
      getOwnPropertyDescriptor: function (_, k) { return data.has(k) ? { value: data.get(k), writable: true, enumerable: true, configurable: true } : undefined; },
    });
  }
  ['localStorage', 'sessionStorage'].forEach(function (name) {
    try { if (window[name]) return; } catch (_) {}
    var store = memory();
    try { Object.defineProperty(window, name, { get: function () { return store; }, configurable: true, enumerable: true }); } catch (_) {}
  });
})();
