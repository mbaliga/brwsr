import QtQuick 2.15
import Lomiri.Components 1.3
import Lomiri.Content 1.3

// Ubuntu Touch only: an app can't reach your files or other apps directly, so sharing a page,
// handing over a download and choosing a file to send all go through the system's own chooser.
Item {
    id: hub
    property var browser
    property var ask: null            // a page waiting for files
    property var shipment: null       // {type, handler, url | text}
    property var transfer: null
    visible: shipment !== null || ask !== null

    function share(url) { shipment = { type: ContentType.Links, handler: ContentHandler.Share, url: url }; }
    function hand(path) {
        var ext = path.split(".").pop().toLowerCase();
        var type = /^(png|jpe?g|gif|webp|svg|heic|avif)$/.test(ext) ? ContentType.Pictures : /^(mp4|webm|mkv|mov)$/.test(ext) ? ContentType.Videos
            : /^(mp3|ogg|flac|m4a|wav|opus)$/.test(ext) ? ContentType.Music : /^(pdf|txt|odt|docx?|csv|xlsx?|pptx?)$/.test(ext) ? ContentType.Documents : ContentType.All;
        shipment = { type: type, handler: ContentHandler.Destination, url: shell.fileUrl(path) };
    }
    function pick(request) {
        ask = request;
        var a = (request.acceptedMimeTypes || []).join(",");
        picker.contentType = /image/.test(a) ? ContentType.Pictures : /video/.test(a) ? ContentType.Videos : /audio/.test(a) ? ContentType.Music : ContentType.All;
    }
    function finish(files) {
        var r = ask; ask = null; shipment = null; transfer = null;
        if (r) { if (files && files.length) r.dialogAccept(files); else r.dialogReject(); }
    }

    Component { id: thing; ContentItem { } }

    Rectangle { anchors.fill: parent; color: Ink.near }
    MouseArea { anchors.fill: parent }
    ContentPeerPicker {
        id: picker
        anchors.fill: parent
        visible: hub.visible
        showTitle: true
        contentType: hub.shipment ? hub.shipment.type : ContentType.All
        handler: hub.ask ? ContentHandler.Source : hub.shipment ? hub.shipment.handler : ContentHandler.Destination
        onCancelPressed: hub.finish(null)
        onPeerSelected: {
            peer.selectionType = hub.ask && hub.ask.mode === 1 ? ContentTransfer.Multiple : ContentTransfer.Single;
            var t = peer.request();
            if (hub.ask) { hub.transfer = t; return; }
            var send = hub.shipment;
            hub.shipment = null;
            t.items = [thing.createObject(hub, { url: send.url })];
            t.state = ContentTransfer.Charged;
        }
    }
    Connections {
        target: hub.transfer
        function onStateChanged() {
            if (hub.transfer.state === ContentTransfer.Charged) {
                var files = [];
                for (var i = 0; i < hub.transfer.items.length; i++) files.push(hub.transfer.items[i].url.toString().replace(/^file:\/\//, ""));
                hub.finish(files);
            } else if (hub.transfer.state === ContentTransfer.Aborted) hub.finish(null);
        }
    }
}
