import QtQuick
import QtQuick.Layouts
import VoiceStudio

// The state of a processing stage as the engine runs it (EngineController.stages): an icon, a label and a colour,
// so it reads without relying on colour. `compact` shows only the icon and a dot-sized footprint (tab bar).
Rectangle {
    id: root

    property var stage: ({})          // an entry of backend.stages
    property bool compact: false
    readonly property string state_: stage && stage.state !== undefined ? stage.state : "standby"
    readonly property color tone: Theme.stageColor(state_)

    implicitHeight: compact ? 18 : 24
    implicitWidth: compact ? 18 : row.implicitWidth + 16
    radius: height / 2
    color: compact ? "transparent" : Theme.mutedFor(tone)
    border.color: compact ? "transparent" : Qt.rgba(tone.r, tone.g, tone.b, 0.35)

    Accessible.role: Accessible.StaticText
    Accessible.name: (stage && stage.label ? stage.label : "") + (stage && stage.detail ? ": " + stage.detail : "")

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Text {
            id: statusIcon
            text: Theme.stageIcon(root.state_)
            font.family: Theme.iconFont
            font.pixelSize: root.compact ? 11 : 10
            color: root.tone
            RotationAnimation on rotation {
                running: root.state_ === "loading"
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 1600
                // The spin stops at whatever angle it has reached: the next icon (the check) must be upright.
                onStopped: statusIcon.rotation = 0
            }
        }
        Text {
            visible: !root.compact
            text: root.stage && root.stage.label !== undefined ? root.stage.label : ""
            color: Theme.text
            font.pixelSize: Theme.fontCaption
            font.weight: Font.DemiBold
        }
    }
}
