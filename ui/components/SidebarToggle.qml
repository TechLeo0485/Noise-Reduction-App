import QtQuick
import QtQuick.Layouts
import VoiceStudio

// A persistent on/off control in the sidebar (processing power, microphone mute): icon and label, or only the icon
// while the sidebar is collapsed. `checked` fills it with `tone`, and the label always states the current state.
Rectangle {
    id: root

    property string icon
    property string text
    property string tooltip
    property bool checked: false
    property bool collapsed: false
    property color tone: Theme.accent
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 36
    radius: Theme.radiusSmall
    color: checked ? Qt.rgba(tone.r, tone.g, tone.b, mouse.containsMouse ? 0.28 : 0.20)
                   : (mouse.containsMouse ? Theme.surfaceHover : Theme.surface)
    border.color: activeFocus ? Theme.accentHover : checked ? Qt.rgba(tone.r, tone.g, tone.b, 0.55) : Theme.border
    border.width: activeFocus ? 2 : 1
    Behavior on color { ColorAnimation { duration: 90 } }

    activeFocusOnTab: true
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: text
    Accessible.onPressAction: root.clicked()

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.collapsed ? 0 : 12
        anchors.rightMargin: root.collapsed ? 0 : 10
        spacing: 10
        Text {
            Layout.fillWidth: root.collapsed
            horizontalAlignment: Text.AlignHCenter
            text: root.icon
            font.family: Theme.iconFont
            font.pixelSize: 14
            color: root.checked ? root.tone : Theme.textSecondary
        }
        Text {
            visible: !root.collapsed
            Layout.fillWidth: true
            text: root.text
            color: root.checked ? Theme.text : Theme.textSecondary
            font.pixelSize: Theme.fontSmall + 1
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Rectangle { // state dot
            visible: !root.collapsed
            implicitWidth: 7
            implicitHeight: 7
            radius: 4
            color: root.checked ? root.tone : Theme.textDisabled
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    ToolTipArea { anchors.fill: parent; text: root.tooltip }
}
