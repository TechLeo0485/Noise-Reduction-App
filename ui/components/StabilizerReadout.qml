import QtQuick
import QtQuick.Layouts
import VoiceStudio

// What the voice stabilizer is correcting right now: the level it adds or removes and the low end it trims
// (close to the microphone) or restores (further away).
RowLayout {
    id: root

    readonly property real gainDb: backend.stabilizerGainDb
    readonly property real toneDb: backend.stabilizerToneDb

    Layout.fillWidth: true
    spacing: 10

    Repeater {
        model: [
            { label: "Level", value: root.gainDb, range: 12, hint: root.gainDb > 1 ? "you are quieter than usual"
                                                     : root.gainDb < -1 ? "you are louder than usual" : "as usual" },
            { label: "Low end", value: root.toneDb, range: 8, hint: root.toneDb < -1 ? "close to the mic"
                                                     : root.toneDb > 1 ? "further from the mic" : "as usual" }
        ]
        Rectangle {
            required property var modelData
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: col.implicitHeight + 26
            radius: Theme.radiusSmall
            color: Theme.surfaceRaised
            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 4
                Text {
                    text: modelData.label
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontCaption
                }
                Text {
                    text: Theme.signed(modelData.value, 1, "dB")
                    color: Theme.text
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Rectangle { // turned down to the left of the middle, lifted to the right
                    id: track
                    readonly property real part: Math.max(-1, Math.min(1, modelData.value / modelData.range))
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.bottomMargin: 2
                    implicitHeight: 4
                    radius: 2
                    color: Theme.surfaceHover
                    Rectangle {
                        x: track.width / 2 + Math.min(0, track.part) * track.width / 2
                        width: Math.abs(track.part) * track.width / 2
                        height: parent.height
                        radius: 2
                        color: Theme.accent
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 2
                        height: 10
                        radius: 1
                        color: Theme.borderStrong
                    }
                }
                Text {
                    text: modelData.hint
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontCaption
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
