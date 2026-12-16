import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Horizontal tabs across the top of a page (Voice, Setup). model: [{ key, title, icon, stage }] where `stage` names an
// entry of backend.stages. With `chain` the tabs read as the signal chain: numbered steps joined by arrows from the
// microphone to the virtual microphone, each with the stage's real state. Left / Right move between tabs.
Rectangle {
    id: root

    property var model: []
    property string currentKey
    property bool chain: false
    signal picked(string key)

    readonly property bool roomy: width > 900 // room for the microphone / output end points
    readonly property int count: model.length

    function move(delta) {
        for (let i = 0; i < count; ++i) {
            if (model[i].key === currentKey) {
                const next = Math.max(0, Math.min(count - 1, i + delta))
                picked(model[next].key)
                return
            }
        }
    }

    Layout.fillWidth: true
    implicitHeight: chain ? 54 : 42
    radius: Theme.radius
    color: Theme.surface
    border.color: Theme.border
    activeFocusOnTab: true
    Keys.onLeftPressed: move(-1)
    Keys.onRightPressed: move(1)
    Accessible.role: Accessible.PageTabList

    Rectangle { // keyboard focus ring
        anchors.fill: parent
        anchors.margins: -2
        radius: parent.radius + 2
        color: "transparent"
        border.color: Theme.accent
        border.width: 2
        visible: root.activeFocus
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 2

        // Microphone end of the chain
        Text {
            visible: root.chain && root.roomy
            text: ""
            font.family: Theme.iconFont
            font.pixelSize: 14
            color: Theme.textSecondary
            Layout.leftMargin: 8
            Layout.rightMargin: 2
            Accessible.ignored: true
        }

        Repeater {
            model: root.model
            RowLayout {
                id: cell
                required property var modelData
                required property int index
                readonly property bool selected: modelData.key === root.currentKey
                readonly property var stage: modelData.stage !== undefined ? backend.stages[modelData.stage] : undefined
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1 // equal tabs, whatever their titles (one was squeezed out in narrow windows)
                Layout.minimumWidth: 0
                spacing: 2

                Text { // arrow between steps
                    visible: root.chain && (cell.index > 0 || root.roomy)
                    text: "" // ChevronRight
                    font.family: Theme.iconFont
                    font.pixelSize: 9
                    color: Theme.textDisabled
                    Accessible.ignored: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusSmall
                    color: cell.selected ? Theme.surfaceRaised : (tabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent")
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: cell.modelData.title + (cell.stage ? ", " + cell.stage.label : "")
                    Accessible.selected: cell.selected

                    Rectangle { // selected marker
                        visible: cell.selected
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 8 // clear of the rounded corners
                        anchors.rightMargin: 8
                        height: 2
                        radius: 1
                        color: Theme.accent
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        anchors.topMargin: root.chain ? 6 : 0
                        anchors.bottomMargin: root.chain ? 8 : 0
                        spacing: 1

                        RowLayout { // step number and state (chain only)
                            visible: root.chain
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                text: (cell.index + 1 < 10 ? "0" : "") + (cell.index + 1)
                                color: cell.selected ? Theme.accent : Theme.textDisabled
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.6
                            }
                            Item { Layout.fillWidth: true }
                            StageStatus {
                                visible: cell.stage !== undefined
                                stage: cell.stage !== undefined ? cell.stage : ({})
                                compact: true
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: !root.chain
                            spacing: 8
                            Text {
                                visible: !root.chain && cell.modelData.icon !== undefined
                                text: cell.modelData.icon !== undefined ? cell.modelData.icon : ""
                                font.family: Theme.iconFont
                                font.pixelSize: 13
                                color: cell.selected ? Theme.accent : Theme.textSecondary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: cell.modelData.title
                                color: cell.selected ? Theme.text : Theme.textSecondary
                                font.pixelSize: Theme.fontBody
                                font.weight: cell.selected ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                // Bypassed stages read dimmer in the chain; the status icon says why.
                                opacity: root.chain && cell.stage !== undefined && !cell.selected
                                         && (cell.stage.state === "bypassed" || cell.stage.state === "standby") ? 0.6 : 1.0
                            }
                        }
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.picked(cell.modelData.key)
                    }
                    ToolTipArea {
                        anchors.fill: parent
                        text: cell.stage !== undefined ? cell.modelData.title + ": " + cell.stage.label
                                                         + (cell.stage.detail ? " - " + cell.stage.detail : "") : ""
                    }
                }
            }
        }

        // Virtual-microphone end of the chain
        Text {
            visible: root.chain && root.roomy
            text: ""
            font.family: Theme.iconFont
            font.pixelSize: 9
            color: Theme.textDisabled
            Accessible.ignored: true
        }
        Text {
            visible: root.chain && root.roomy
            text: ""
            font.family: Theme.iconFont
            font.pixelSize: 14
            color: Theme.textSecondary
            Layout.leftMargin: 2
            Layout.rightMargin: 8
            Accessible.ignored: true
        }
    }
}
