import QtQuick
import QtQuick.Layouts
import VoiceStudio

// One global shortcut on one line: what it does, "Turn off" / "Use <default>" links and its keys (click to change).
// Below it, only when needed: what to press while capturing, or why the shortcut is not active.
// `modelData` is an entry of hotkeys.items.
ColumnLayout {
    id: root

    required property var modelData
    property bool divider: true
    readonly property bool capturing: hotkeys.capturing === modelData.action
    readonly property bool off: modelData.text === ""

    Layout.fillWidth: true
    spacing: 6

    Rectangle {
        visible: root.divider
        Layout.fillWidth: true
        Layout.bottomMargin: 6
        implicitHeight: 1
        color: Theme.border
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 16
        Text {
            text: root.modelData.label
            color: root.off ? Theme.textSecondary : Theme.text
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        LinkText {
            text: "Use " + root.modelData.defaultText
            visible: !root.capturing && root.modelData.text !== root.modelData.defaultText
            onClicked: hotkeys.restoreDefault(root.modelData.action)
        }
        LinkText {
            text: "Turn off"
            visible: !root.capturing && !root.off
            onClicked: hotkeys.clear(root.modelData.action)
        }
        VsButton {
            text: root.capturing ? "Press keys..." : (root.off ? "Off" : root.modelData.text)
            primary: root.capturing
            font.family: root.capturing || root.off ? Theme.fontFamily : Theme.monoFamily
            tooltip: root.capturing ? "Click again or press Esc to cancel" : "Click to choose other keys"
            Layout.preferredWidth: 170
            onClicked: root.capturing ? hotkeys.cancelCapture() : hotkeys.capture(root.modelData.action)
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSmall
        color: root.capturing ? Theme.textSecondary : Theme.warning
        text: root.capturing ? hotkeys.message : root.modelData.error
        visible: text !== ""
    }
}
