import QtQuick 2.15

// The few marks brwsr needs, drawn as strokes so they stay sharp and share one weight.
Canvas {
    id: g
    property string name
    property color color: "white"
    width: 20; height: 20
    antialiasing: true
    onNameChanged: requestPaint()
    onColorChanged: requestPaint()
    onPaint: {
        var c = getContext("2d"), s = width / 20;
        c.reset();
        c.scale(s, s);
        c.strokeStyle = g.color; c.fillStyle = g.color;
        c.lineWidth = 2; c.lineCap = "round"; c.lineJoin = "round";
        function line(p) { c.beginPath(); c.moveTo(p[0], p[1]); for (var i = 2; i < p.length; i += 2) c.lineTo(p[i], p[i + 1]); c.stroke(); }
        switch (name) {
        case "Back": line([16, 10, 4, 10]); line([9, 5, 4, 10, 9, 15]); break;
        case "Forward": line([4, 10, 16, 10]); line([11, 5, 16, 10, 11, 15]); break;
        case "Reload":
            c.beginPath(); c.arc(10, 10, 6, -Math.PI * 0.18, Math.PI * 1.5, false); c.stroke();
            line([7.6, 1.6, 10.2, 4, 7.6, 6.4]); break;
        case "Share": line([10, 12.5, 10, 3]); line([6.2, 6.6, 10, 2.8, 13.8, 6.6]); line([4, 11, 4, 16.5, 16, 16.5, 16, 11]); break;
        case "Wall": for (var x = 0; x < 2; x++) for (var y = 0; y < 2; y++) c.fillRect(2.5 + x * 8.5, 2.5 + y * 8.5, 6.5, 6.5); break;
        case "Close": line([5, 5, 15, 15]); line([15, 5, 5, 15]); break;
        case "Plus": line([10, 4, 10, 16]); line([4, 10, 16, 10]); break;
        case "Up": line([4.5, 12.5, 10, 7, 15.5, 12.5]); break;
        case "Down": line([4.5, 7.5, 10, 13, 15.5, 7.5]); break;
        case "Check": line([4, 10.5, 8.2, 14.6, 16, 5.8]); break;
        case "Search": c.beginPath(); c.arc(8.8, 8.8, 5.2, 0, Math.PI * 2); c.stroke(); line([12.8, 12.8, 16.6, 16.6]); break;
        case "Clock": c.beginPath(); c.arc(10, 10, 7.2, 0, Math.PI * 2); c.stroke(); line([10, 5.8, 10, 10.4, 13, 12.2]); break;
        case "Dots": for (var i = 0; i < 3; i++) { c.beginPath(); c.arc(10, 4.5 + i * 5.5, 1.6, 0, Math.PI * 2); c.fill(); } break;
        }
    }
}
