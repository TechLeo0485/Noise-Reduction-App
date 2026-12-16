import QtQuick
import QtQuick.Layouts
import VoiceStudio

// A processing stage on Home: its name, real state (backend.stages) and the same switch as the stage's Voice tab
// (both set the one engine parameter, so they can never disagree). Clicking the name opens the tab.
RowLayout {
    id: root

    property string icon
    property string title
    property string stageKey
    property string switchKey
    property string detail            // overrides the stage's own detail line
    property bool switchEnabled: true
    signal open()
    signal switchToggled(bool value)  // set when the switch needs custom handling (e.g. a confirmation)
    property bool customSwitch: false

    readonly property var stage: backend.stages[stageKey] !== undefined ? backend.stages[stageKey] : ({})
    readonly property bool on: backend.params[switchKey] === true

    Layout.fillWidth: true
    spacing: 10

    Rectangle {
        implicitWidth: 30
        implicitHeight: 30
        radius: 8
        color: root.on ? Theme.accentMuted : Theme.surfaceRaised
        Text {
            anchors.centerIn: parent
            text: root.icon
            font.family: Theme.iconFont
            font.pixelSize: 13
            color: root.on ? Theme.accent : Theme.textSecondary
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 1
        RowLayout {
            spacing: 6
            Layout.fillWidth: true
            Text {
                text: root.title
                color: titleMouse.containsMouse ? Theme.accentHover : Theme.text
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
                font.underline: titleMouse.containsMouse
                MouseArea {
                    id: titleMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.open()
                }
            }
            StageStatus { stage: root.stage; compact: true }
            Item { Layout.fillWidth: true }
        }
        Text {
            Layout.fillWidth: true
            text: root.detail !== "" ? root.detail : (root.stage.detail !== undefined ? root.stage.detail : "")
            color: root.stage.state === "error" || root.stage.state === "unavailable" ? Theme.danger
                   : root.stage.state === "loading" || root.stage.state === "degraded" ? Theme.warning
                   : Theme.textSecondary
            font.pixelSize: Theme.fontCaption
            elide: Text.ElideRight
            wrapMode: Text.WordWrap
            // A problem is shown in full, e.g. "Getting ready - your microphone is silenced".
            maximumLineCount: ["error", "unavailable", "loading", "degraded"].includes(root.stage.state) ? 2 : 1
        }
    }

    VsSwitch {
        Layout.fillWidth: false
        enabled: root.switchEnabled || root.on
        checked: root.on
        accessibleName: root.title
        onToggled: (value) => {
            if (root.customSwitch)
                root.switchToggled(value)
            else
                backend.setParam(root.switchKey, value)
        }
    }
}
