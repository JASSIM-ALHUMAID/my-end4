pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland

AnimatedImage {
    id: root

    required property string path
    required property int fillMode
    readonly property bool ready: status === Image.Ready
    readonly property bool shouldPlay: !GlobalStates.screenLocked

    source: path ? "file://" + path : ""
    asynchronous: true
    fillMode: root.fillMode
    paused: !shouldPlay
    mipmap: true
    smooth: true
}
