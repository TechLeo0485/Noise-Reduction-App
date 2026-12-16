import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceStudio

// A modal question with two buttons, for actions that change or delete something. `danger` colours the confirm
// button red. Esc and Cancel close it without doing anything.
Dialog {
    id: root

    property string text
    property string confirmText: "OK"
    property string cancelText: "Cancel"
    property string altText            // optional third choice between Cancel and the confirm button
    signal alternate()
    property bool danger: false
    property alias extraContent: extra.data

    parent: Overlay.overlay
    anchors.centerIn: parent
    modal: true
    focus: true
    width: Math.min(440, parent ? parent.width - 80 : 440)
    padding: 22
    topPadding: 0

    background: Rectangle {
        color: Theme.surface
        radius: Theme.radius
        border.color: Theme.borderStrong
    }
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }

    header: Text {
        text: root.title
        color: Theme.text
        font.pixelSize: Theme.fontHeading + 1
        font.weight: Font.DemiBold
        padding: 22
        bottomPadding: 10
        wrapMode: Text.WordWrap
    }

    contentItem: ColumnLayout {
        spacing: 12
        Text {
            Layout.fillWidth: true
            text: root.text
            color: Theme.textSecondary
            font.pixelSize: Theme.fontBody
            wrapMode: Text.WordWrap
            textFormat: Text.StyledText
        }
        ColumnLayout {
            id: extra
            Layout.fillWidth: true
            spacing: 8
        }
    }

    footer: Item {
        implicitHeight: buttons.implicitHeight + 22 + 4
        RowLayout {
            id: buttons
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 22
            anchors.topMargin: 4
            spacing: 10
            VsButton {
                id: cancelButton
                text: root.cancelText
                onClicked: root.reject()
            }
            VsButton {
                visible: root.altText !== ""
                text: root.altText
                onClicked: {
                    root.close()
                    root.alternate()
                }
            }
            VsButton {
                id: confirmButton
                text: root.confirmText
                primary: !root.danger
                danger: root.danger
                onClicked: root.accept()
            }
        }
    }

    // A key press right after opening must not delete or reset anything.
    onOpened: (root.danger ? cancelButton : confirmButton).forceActiveFocus()
}
