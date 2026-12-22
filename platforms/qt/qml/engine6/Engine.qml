import QtQuick
import QtWebEngine

// Qt 6's web view. What differs from Qt 5.15 is here and in its twin; the rest is in Page.qml.
WebEngineView {
    id: v
    readonly property int ours: WebEngineScript.ApplicationWorld
    readonly property int tappedLink: WebEngineNavigationRequest.LinkClickedNavigation
    readonly property int redirect: WebEngineNavigationRequest.RedirectNavigation
    readonly property int goingBack: WebEngineNavigationRequest.BackForwardNavigation
    readonly property int reloading: WebEngineNavigationRequest.ReloadNavigation
    readonly property int certificateDomain: WebEngineLoadingInfo.CertificateErrorDomain
    readonly property int httpDomain: WebEngineLoadingInfo.HttpErrorDomain
    readonly property int dnsDomain: WebEngineLoadingInfo.DnsErrorDomain
    readonly property int frozen: WebEngineView.LifecycleState.Frozen
    readonly property int active: WebEngineView.LifecycleState.Active

    signal windowWanted(var request, bool tapped)

    /** [list]: what shell.pageScripts() gives. */
    function install(list) {
        var out = [];
        for (var i = 0; i < list.length; i++) out.push({
            name: list[i].name, sourceCode: list[i].code, injectionPoint: WebEngineScript.DocumentCreation,
            worldId: list[i].world === "ours" ? WebEngineScript.ApplicationWorld : WebEngineScript.MainWorld, runsOnSubFrames: list[i].frames
        });
        v.userScripts.collection = out;
    }
    function cut() { triggerWebAction(WebEngineView.Cut); }
    function paste() { triggerWebAction(WebEngineView.Paste); }
    function selectAll() { triggerWebAction(WebEngineView.SelectAll); }
    function refuse(request) { request.reject(); }

    onNewWindowRequested: function(request) { v.windowWanted(request, request.userInitiated); }
    onRegisterProtocolHandlerRequested: function(request) { request.reject(); }

    // Location, camera, microphone, screen, files: no, and nothing on the page can change that.
    // The signals changed name over the years; whichever this version has is answered.
    Connections {
        target: v
        ignoreUnknownSignals: true
        function onPermissionRequested(permission) { permission.deny(); }
        function onFeaturePermissionRequested(origin, feature) { v.grantFeaturePermission(origin, feature, false); }
        function onDesktopMediaRequested(request) { request.cancel(); }
        function onFileSystemAccessRequested(request) { request.reject(); }
        function onWebAuthUxRequested(request) { request.cancel(); }
    }
}
