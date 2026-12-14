import QtQuick
import QtQuick.Layouts
import VoiceStudio

// One live measurement: label, value, and where it comes from ("measured" or "estimate"), so estimates are never
// shown as measurements. A value of "" shows "n/a" with `missingText` as the explanation.
Rectangle {
    id: root

    property string label
    property string value
    property string caption
    property string source: "measured"      // measured | estimate | ""
    property color tone: Theme.text
    property string missingText: "Not available on this PC"
    property string tooltip
    property bool dense: false              // no caption line (Home on short windows; the tooltip still explains)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + (dense ? 14 : 22)
    implicitWidth: 120
    radius: Theme.radiusSmall
    color: Theme.surfaceRaised
    border.color: Theme.border

    Accessible.role: Accessible.StaticText
    Accessible.name: label + ": " + (value !== "" ? value : "not available")

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                Layout.fillWidth: true
                text: root.label
                color: Theme.textSecondary
                font.pixelSize: Theme.fontCaption
                elide: Text.ElideRight
            }
            Text {
                visible: root.source !== "" && root.value !== ""
                text: root.source
                color: Theme.textDisabled
                font.pixelSize: 9
                font.letterSpacing: 0.4
                font.capitalization: Font.AllUppercase
            }
        }
        Text {
            text: root.value !== "" ? root.value : "n/a"
            color: root.value !== "" ? root.tone : Theme.textDisabled
            font.pixelSize: 18
            font.weight: Font.DemiBold
            font.family: Theme.fontFamily
        }
        Text {
            Layout.fillWidth: true
            visible: text !== "" && !root.dense
            text: root.value !== "" ? root.caption : root.missingText
            color: Theme.textSecondary
            font.pixelSize: Theme.fontCaption
            elide: Text.ElideRight
        }
    }

    ToolTipArea { anchors.fill: parent; text: root.tooltip }
}
