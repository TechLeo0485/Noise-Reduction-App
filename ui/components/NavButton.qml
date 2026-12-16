import QtQuick
import QtQuick.Layouts
import VoiceStudio

// A sidebar entry: icon and label, or only the icon (with a tooltip) while the sidebar is collapsed.
// Keyboard: Tab to focus, Enter or Space to open.
Rectangle {
    id: root

    property string icon
    property string text
    property string badge          // non-empty: a small warning dot (e.g. Setup needs attention)
    property color badgeColor: Theme.warning
    property bool active: false
    property bool collapsed: false
    property bool secondary: false // Help: quieter than the main pages
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: secondary ? 34 : 38
    radius: Theme.radiusSmall
    color: active ? Theme.surfaceRaised : (mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
    Behavior on color { ColorAnimation { duration: 90 } }

    activeFocusOnTab: true
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
    Accessible.role: Accessible.Button
    Accessible.name: text + (badge !== "" ? " (needs attention)" : "")
    Accessible.onPressAction: root.clicked()

    Rectangle { // selected marker
        visible: root.active
        width: 3
        height: parent.height - 12
        radius: 2
        color: Theme.accent
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
    }
    Rectangle { // keyboard focus ring
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.collapsed ? 0 : 12
        anchors.rightMargin: root.collapsed ? 0 : 10
        spacing: 11
        Item {
            Layout.fillWidth: root.collapsed
            Layout.preferredWidth: root.collapsed ? -1 : 18
            Layout.fillHeight: true
            Text {
                anchors.centerIn: parent
                text: root.icon
                font.family: Theme.iconFont
                font.pixelSize: root.secondary ? 14 : 16
                color: root.active ? Theme.accent : Theme.textSecondary
            }
            Rectangle { // badge on the icon while collapsed
                visible: root.collapsed && root.badge !== ""
                width: 7
                height: 7
                radius: 4
                color: root.badgeColor
                x: parent.width / 2 + 6
                y: parent.height / 2 - 10
            }
        }
        Text {
            visible: !root.collapsed
            text: root.text
            font.pixelSize: root.secondary ? Theme.fontBody : 14
            font.weight: root.active ? Font.DemiBold : Font.Normal
            color: root.active ? Theme.text : Theme.textSecondary
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Rectangle {
            visible: !root.collapsed && root.badge !== ""
            implicitWidth: 7
            implicitHeight: 7
            radius: 4
            color: root.badgeColor
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    ToolTipArea { anchors.fill: parent; text: root.collapsed ? root.text : "" }
}
