import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Stage 1 - Input: microphone volume, rumble filter and click remover (VoiceProcessingChain: input gain ->
// high-pass -> click remover). The stage itself always runs; its two filters can be bypassed one by one.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var p: backend.params
    readonly property var su: backend.setup
    readonly property var features: backend.stages.input !== undefined && backend.stages.input.features !== undefined
                                    ? backend.stages.input.features : ({})

    StageHeader {
        title: "Input"
        purpose: "Your microphone as VoiceStudio receives it, before anything else changes it."
        icon: ""
        stageKey: "input"
        resetStage: "input"
        resetText: "Microphone volume, rumble filter and click remover go back to their defaults."
        LevelMeter { label: "Microphone"; levelDb: backend.inputLevelDb }
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Microphone"
            subtitle: page.su.micName !== undefined && page.su.micName !== "" ? page.su.micName : "No microphone active"
            icon: ""
            actions: LinkText { text: "Change"; onClicked: page.openPage("setup/devices") }

            VsSlider {
                label: "Microphone volume"
                hint: "Aim for \"Good\" on the meter while you talk normally"
                unit: "dB"
                from: -24
                to: 24
                stepSize: 0.5
                value: page.p.inputGainDb !== undefined ? page.p.inputGainDb : 0
                onMoved: (v) => backend.setParam("inputGainDb", v)
            }
            VsSwitch {
                label: "Mute microphone"
                description: "Sends silence to your calls. The meters keep working so you can check your level."
                checked: page.p.masterMute === true
                onToggled: (value) => backend.setParam("masterMute", value)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Theme.spacing

            Card {
                title: "Rumble filter"
                subtitle: page.p.highPassEnabled === true ? "Removing everything below " + Math.round(page.p.highPassHz) + " Hz"
                                                          : "Bypassed - no CPU used"
                icon: ""
                actions: StageStatus { compact: true; stage: ({ state: page.features.highPass === true ? "active" : "bypassed" }) }
                ParamSwitch { paramKey: "highPassEnabled"; description: "Removes rumble, desk bumps and low hum below the cutoff." }
                ParamSlider { paramKey: "highPassHz"; enabled: page.p.highPassEnabled === true }
            }

            Card {
                title: "Clicks and taps"
                subtitle: page.p.clickRemovalEnabled === true ? "On - adds 8 ms of delay" : "Bypassed - no CPU used, no delay"
                icon: ""
                actions: StageStatus { compact: true; stage: ({ state: page.features.clickRemoval === true ? "active" : "bypassed" }) }
                ParamSwitch {
                    paramKey: "clickRemovalEnabled"
                    description: "Experimental. Turns down mouse clicks, keys and taps between your words. It catches about "
                                 + "half of them and can slightly soften some consonants, so it is off by default."
                }
            }
        }
    }
}
