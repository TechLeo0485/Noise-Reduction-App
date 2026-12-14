import QtQuick
import QtQuick.Layouts
import VoiceStudio

// The top of a Voice tab: what the stage does, its real state (EngineController.stages), the delay it adds now,
// its main switch and "Reset to default". Required stages (input, output) have no switch and say so.
// Below the header row, any extra content (e.g. a meter) can be added as children.
Rectangle {
    id: root

    property string title
    property string purpose
    property string icon
    property string stageKey             // entry of backend.stages
    property string switchKey            // parameter of the stage switch; "" = the stage always runs
    property string switchLabel: "On"
    property string resetStage           // EngineController::resetStage() id; "" = no reset link
    property string resetText: "Every setting on this tab goes back to its default. The on/off switch stays as it is."
    property bool switchEnabled: true    // e.g. isolation without a recorded voice
    property string requiredText: "Always on"
    default property alias content: extra.data

    readonly property var stage: backend.stages[stageKey] !== undefined ? backend.stages[stageKey] : ({})
    readonly property bool stageOn: switchKey === "" || backend.params[switchKey] === true

    signal switchToggled(bool value)     // custom handling; the default sets switchKey

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 2 * Theme.cardPadding
    radius: Theme.radius
    color: Theme.surface
    border.color: root.stageOn ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Theme.border

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.cardPadding
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Rectangle {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 38
                implicitHeight: 38
                radius: 10
                color: root.stageOn ? Theme.accentMuted : Theme.surfaceRaised
                Text {
                    anchors.centerIn: parent
                    text: root.icon
                    font.family: Theme.iconFont
                    font.pixelSize: 16
                    color: root.stageOn ? Theme.accent : Theme.textSecondary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                RowLayout {
                    spacing: 10
                    Layout.fillWidth: true
                    Text {
                        text: root.title
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading + 1
                        font.weight: Font.DemiBold
                    }
                    StageStatus { stage: root.stage }
                    Rectangle { // delay this stage adds right now
                        visible: root.stage.latencyMs !== undefined && root.stage.latencyMs > 0.05
                        implicitHeight: 22
                        implicitWidth: latencyText.implicitWidth + 14
                        radius: 11
                        color: Theme.surfaceRaised
                        Text {
                            id: latencyText
                            anchors.centerIn: parent
                            text: "+" + Theme.fmt(root.stage.latencyMs, root.stage.latencyMs < 10 ? 1 : 0, "ms")
                            color: Theme.textSecondary
                            font.pixelSize: Theme.fontCaption
                            font.family: Theme.monoFamily
                        }
                        ToolTipArea { anchors.fill: parent; text: "Delay this stage adds right now (measured from the engine)." }
                    }
                    Item { Layout.fillWidth: true }
                }
                Text {
                    Layout.fillWidth: true
                    text: root.purpose
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== "" && root.stageOn   // bypassed: the notice below says it
                    text: root.stage.detail !== undefined ? root.stage.detail : ""
                    color: Theme.stageColor(root.stage.state)
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                spacing: 8
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    visible: root.switchKey !== ""
                    spacing: 10
                    Text {
                        text: root.stageOn ? root.switchLabel : "Off"
                        color: root.stageOn ? Theme.text : Theme.textSecondary
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }
                    VsSwitch {
                        Layout.fillWidth: false
                        enabled: root.switchEnabled || root.stageOn
                        checked: root.stageOn
                        accessibleName: root.title
                        onToggled: (value) => {
                            if (root.switchKey !== "")
                                backend.setParam(root.switchKey, value)
                            root.switchToggled(value)
                        }
                    }
                }
                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    visible: root.switchKey === ""
                    implicitHeight: 24
                    implicitWidth: requiredLabel.implicitWidth + 16
                    radius: 12
                    color: Theme.surfaceRaised
                    Text {
                        id: requiredLabel
                        anchors.centerIn: parent
                        text: root.requiredText
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fontCaption
                    }
                }
                LinkText {
                    Layout.alignment: Qt.AlignRight
                    visible: root.resetStage !== ""
                    text: "Reset to default"
                    onClicked: confirm.open()
                }
            }
        }

        // Bypassed: the settings below stay as they are and can still be changed.
        Rectangle {
            visible: !root.stageOn
            Layout.fillWidth: true
            implicitHeight: bypassRow.implicitHeight + 16
            radius: Theme.radiusSmall
            color: Theme.surfaceRaised
            RowLayout {
                id: bypassRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 10
                Text {
                    text: ""
                    font.family: Theme.iconFont
                    font.pixelSize: 12
                    color: Theme.textSecondary
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    text: "Bypassed: this stage uses no CPU and adds no delay. Your settings below are kept and come back "
                          + "exactly as they are when you switch it on."
                }
            }
        }

        ColumnLayout {
            id: extra
            Layout.fillWidth: true
            spacing: 10
            visible: children.length > 0
        }
    }

    ConfirmDialog {
        id: confirm
        title: "Reset " + root.title.toLowerCase() + "?"
        text: root.resetText
        confirmText: "Reset"
        onAccepted: backend.resetStage(root.resetStage)
    }
}
