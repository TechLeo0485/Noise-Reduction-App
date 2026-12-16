import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup > Shortcuts: system-wide keys (GlobalHotkeys). Keys already used by another action are refused while
// capturing; keys taken by another app are shown as not active with the reason.
ScreenPage {
    id: page

    readonly property int conflicts: {
        let n = 0
        for (const item of hotkeys.items)
            if (item.error !== "") ++n
        return n
    }
    readonly property bool allDefault: {
        for (const item of hotkeys.items)
            if (item.text !== item.defaultText) return false
        return true
    }

    Card {
        title: "Keyboard shortcuts"
        subtitle: "Work everywhere, even while you are in a game or call and VoiceStudio is hidden. Click the keys to "
                  + "change them; Esc cancels."
        icon: ""
        actions: VsButton {
            text: "Restore all defaults"
            enabled: !page.allDefault
            onClicked: confirmRestore.open()
        }

        Rectangle {
            visible: page.conflicts > 0
            Layout.fillWidth: true
            implicitHeight: conflictText.implicitHeight + 20
            radius: Theme.radiusSmall
            color: Theme.warningMuted
            border.color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.4)
            Text {
                id: conflictText
                anchors.fill: parent
                anchors.margins: 10
                wrapMode: Text.WordWrap
                color: Theme.warning
                font.pixelSize: Theme.fontSmall
                text: page.conflicts === 1 ? "1 shortcut is not active - see below."
                                           : page.conflicts + " shortcuts are not active - see below."
            }
        }

        Repeater {
            model: hotkeys.items
            HotkeyRow {
                required property int index
                divider: index > 0
            }
        }
    }

    ConfirmDialog {
        id: confirmRestore
        title: "Restore all shortcuts?"
        text: "Every shortcut goes back to its default keys, including ones you switched off."
        confirmText: "Restore"
        onAccepted: hotkeys.restoreAllDefaults()
    }
}
