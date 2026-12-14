import QtQuick
import QtQuick.Layouts
import VoiceStudio

// One line of the Home device summary: a status dot, what the device is for and which device it is.
RowLayout {
    id: root

    property string label
    property string name
    property bool ok: true
    property bool neutral: false        // not in use (e.g. monitoring off): grey instead of green / amber

    readonly property color tone: root.neutral ? Theme.textDisabled : root.ok ? Theme.success : Theme.warning

    Layout.fillWidth: true
    spacing: 10
    Accessible.role: Accessible.StaticText
    Accessible.name: label + ": " + name + (neutral ? "" : ok ? ", working" : ", needs attention")

    Rectangle {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 8
        implicitHeight: 8
        radius: 4
        color: root.tone
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        Text {
            text: root.label
            color: Theme.textSecondary
            font.pixelSize: Theme.fontCaption
        }
        Text {
            Layout.fillWidth: true
            text: root.name
            color: root.neutral ? Theme.textSecondary : Theme.text
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
    }
}
