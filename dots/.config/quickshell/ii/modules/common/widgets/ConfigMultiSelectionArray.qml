import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Flow {
    id: root
    Layout.fillWidth: true
    spacing: 2
    property list<var> options: []
    property string currentValue: ""

    signal selected(var newValue)

    function isSelected(value): bool {
        if (currentValue === "") return false;
        return currentValue.split(",").map(s => s.trim()).includes(String(value));
    }

    function toggleValue(value): string {
        const strVal = String(value);
        let parts = currentValue === "" ? [] : currentValue.split(",").map(s => s.trim()).filter(s => s !== "");
        const idx = parts.indexOf(strVal);
        if (idx >= 0) {
            parts.splice(idx, 1);
        } else {
            parts.push(strVal);
        }
        return parts.join(",");
    }

    Repeater {
        model: root.options
        delegate: SelectionGroupButton {
            id: btn
            required property var modelData
            required property int index
            onYChanged: {
                if (index === 0) {
                    btn.leftmost = true
                } else {
                    var prev = root.children[index - 1]
                    var thisIsOnNewLine = prev && prev.y !== btn.y
                    btn.leftmost = thisIsOnNewLine
                    prev.rightmost = thisIsOnNewLine
                }
            }
            leftmost: index === 0
            rightmost: index === root.options.length - 1
            buttonIcon: modelData.icon || ""
            buttonText: modelData.displayName
            toggled: root.isSelected(modelData.value)
            onClicked: {
                root.selected(root.toggleValue(modelData.value));
            }
        }
    }
}
