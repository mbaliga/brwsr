import QtQuick 2.15
import QtWebEngine 1.10

WebEngineProfile {
    storageName: "brwsr"
    offTheRecord: false
    // Kept in memory only: a cache on disk is a list of where you have been.
    httpCacheType: WebEngineProfile.MemoryHttpCache
    // Only sites you allowed get to set any, and those are meant to last.
    persistentCookiesPolicy: WebEngineProfile.AllowPersistentCookies
    spellCheckEnabled: false
}
