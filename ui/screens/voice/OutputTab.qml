import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Stage 6 - Output: voice volume, mute and limiter, then the final protection (NaN guard and hard clip at 0 dBFS)
// that always runs, and where the result goes.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var p: backend.params
    readonly property var su: backend.setup
    readonly property bool limiterOn: p.limiterEnabled === true

    StageHeader {
        title: "Output"
        purpose: "What others hear: final volume and peak protection, sent to the virtual microphone."
        icon: ""
        stageKey: "output"
        resetStage: "output"
        resetText: "Voice volume and limiter go back to their defaults. Mute stays as it is."
        LevelMeter { label: "What others hear"; levelDb: backend.outputLevelDb }
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Volume and peaks"
            subtitle: "The hard clip at 0 dBFS always stays active"
            icon: ""

            VsSlider {
                label: "Voice volume"
                hint: "Overall level after every effect"
                unit: "dB"
                from: -24
                to: 12
                stepSize: 0.5
                value: page.p.voiceVolumeDb !== undefined ? page.p.voiceVolumeDb : 0
                onMoved: (v) => backend.setParam("voiceVolumeDb", v)
            }
            VsSwitch {
                label: "Mute"
                description: "Sends silence to your calls."
                checked: page.p.masterMute === true
                onToggled: (value) => backend.setParam("masterMute", value)
            }
            ParamSwitch { paramKey: "limiterEnabled"; description: "Catches peaks before they distort. Off: only the clip guard runs." }
            ParamSlider { paramKey: "limiterCeilingDb"; enabled: page.limiterOn }
            ParamSlider { paramKey: "limiterReleaseMs"; enabled: page.limiterOn }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Theme.spacing

            Card {
                title: "Destination"
                subtitle: page.su.outputOk === true ? "Sending to \"" + page.su.outputName + "\""
                          : "Not sending to a virtual microphone"
                icon: ""
                iconColor: page.su.outputOk === true ? Theme.accent : Theme.warning
                actions: LinkText { text: "Devices"; onClicked: page.openPage("setup/devices") }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.StyledText
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    text: page.su.outputOk === true
                          ? "In your call app, choose <b>" + page.su.appMicName + "</b> as the microphone."
                          : "Other apps cannot hear you yet. Open Devices to choose the virtual microphone."
                }
            }

            HearYourselfCard {
                onOpenPage: (key) => page.openPage(key)
            }
        }
    }
}
