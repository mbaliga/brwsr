import QtQuick 2.15
import QtWebEngine 1.10

// Qt 5.15's web view. What differs from Qt 6 is here and in its twin; the rest is in Page.qml.
WebEngineView {
    id: v
    property var code: ({})
    readonly property int ours: WebEngineScript.ApplicationWorld
    readonly property int tappedLink: WebEngineView.LinkClickedNavigation
    readonly property int redirect: WebEngineView.RedirectNavigation
    readonly property int goingBack: WebEngineView.BackForwardNavigation
    readonly property int reloading: WebEngineView.ReloadNavigation
    readonly property int certificateDomain: WebEngineView.CertificateErrorDomain
    readonly property int httpDomain: WebEngineView.HttpErrorDomain
    readonly property int dnsDomain: WebEngineView.DnsErrorDomain
    readonly property int frozen: WebEngineView.LifecycleState.Frozen
    readonly property int active: WebEngineView.LifecycleState.Active

    signal windowWanted(var request, bool tapped)

    /** [list]: what shell.pageScripts() gives. */
    function install(list) {
        var c = {};
        for (var i = 0; i < list.length; i++) c[list[i].name] = list[i].code;
        code = c;
    }
    function cut() { triggerWebAction(WebEngineView.Cut); }
    function paste() { triggerWebAction(WebEngineView.Paste); }
    function selectAll() { triggerWebAction(WebEngineView.SelectAll); }
    function refuse(request) { request.action = WebEngineView.IgnoreRequest; }

    userScripts: [
        WebEngineScript { injectionPoint: WebEngineScript.DocumentCreation; worldId: WebEngineScript.MainWorld; runOnSubframes: true; name: "world"; sourceCode: v.code.world || "" },
        WebEngineScript { injectionPoint: WebEngineScript.DocumentCreation; worldId: WebEngineScript.ApplicationWorld; runOnSubframes: true; name: "bridge"; sourceCode: v.code.bridge || "" },
        WebEngineScript { injectionPoint: WebEngineScript.DocumentCreation; worldId: WebEngineScript.ApplicationWorld; runOnSubframes: true; name: "page"; sourceCode: v.code.page || "" },
        WebEngineScript { injectionPoint: WebEngineScript.DocumentCreation; worldId: WebEngineScript.ApplicationWorld; runOnSubframes: true; name: "sites"; sourceCode: v.code.sites || "" },
        WebEngineScript { injectionPoint: WebEngineScript.DocumentCreation; worldId: WebEngineScript.ApplicationWorld; runOnSubframes: false; name: "top"; sourceCode: v.code.top || "" }
    ]

    onNewViewRequested: function(request) { v.windowWanted(request, request.userInitiated); }
    // Location, camera, microphone, screen: no, and nothing on the page can change that.
    onFeaturePermissionRequested: function(origin, feature) { v.grantFeaturePermission(origin, feature, false); }
    onQuotaRequested: function(request) { request.reject(); }
    onRegisterProtocolHandlerRequested: function(request) { request.reject(); }
}
