pragma ComponentBehavior: Bound
import QtQuick

Image {
    id: root

    required property int fillMode
    readonly property bool ready: status === Image.Ready

    mipmap: true
    fillMode: root.fillMode
    asynchronous: true
    smooth: true
}
