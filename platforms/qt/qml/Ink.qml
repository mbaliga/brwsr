pragma Singleton
import QtQuick 2.15

// brwsr's palette, as on Android: near-black materials, warm ink, one violet accent.
QtObject {
    readonly property color near: "#0A0809"
    readonly property color raised: "#121212"
    readonly property color surface: "#16161A"
    readonly property color surfaceRaised: "#212128"
    readonly property color surfaceHigh: "#2C2C34"
    readonly property color groove: "#050506"
    readonly property color edge: "#3A3A44"
    readonly property color rim: "#29FFFFFF"
    readonly property color text: "#EBECE8E4"
    readonly property color dim: "#8AECE8E4"
    readonly property color faint: "#45ECE8E4"
    readonly property color accent: "#8E7BFF"
    readonly property color bright: "#A593FF"
    readonly property color warning: "#E0941A"
    readonly property color danger: "#E5564B"
    readonly property string mono: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"
}
