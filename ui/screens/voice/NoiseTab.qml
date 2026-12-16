import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceStudio

// Stage 3 - Noise removal: noise suppressor (Simple DSP or AI RNNoise) and noise gate, after isolation in the chain.
// The stage switch bypasses both and keeps their settings; Off on the level picker does the same.
// Situations (presets) live here because they are mostly noise and tone settings.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var p: backend.params
    readonly property bool stageOn: p.noiseRemovalEnabled === true
    readonly property int mode: p.suppressionMode !== undefined ? p.suppressionMode : 1
    readonly property bool suppressionOn: p.suppressionEnabled === true
    readonly property bool gateOn: p.gateEnabled === true
    readonly property var features: backend.stages.noise !== undefined && backend.stages.noise.features !== undefined
                                    ? backend.stages.noise.features : ({})
    readonly property var presetChips: {
        const list = backend.presets
        const chips = []
        for (let i = 0; i < list.length; ++i)
            chips.push({ key: list[i].name, label: list[i].name + (list[i].builtIn ? "" : "  *") })
        return chips
    }

    StageHeader {
        title: "Noise removal"
        purpose: "Removes fans, keyboards, traffic and hum. Other people's voices are handled by Voice isolation."
        icon: ""
        stageKey: "noise"
        switchKey: "noiseRemovalEnabled"
        resetStage: "noise"
        resetText: "The suppressor and gate settings go back to their defaults. The "
                   + "engine (Simple / AI) and the stage switch stay as they are."
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Strength and method"
            subtitle: "Fans, keyboards, traffic, hum"
            icon: ""
            opacity: page.stageOn ? 1.0 : 0.6

            NoiseLevelPicker {}

            Text { text: "How it is removed"; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10
                uniformCellWidths: true
                ModeTile {
                    Layout.fillHeight: true
                    title: "Simple"
                    badge: "LOWEST CPU"
                    description: "Removes steady noise between words. No added delay."
                    selected: page.mode === 0
                    onClicked: backend.setParam("suppressionMode", 0)
                }
                ModeTile {
                    Layout.fillHeight: true
                    title: "AI"
                    badge: "RECOMMENDED"
                    available: backend.rnnoiseAvailable
                    description: "RNNoise. Also removes noise while you speak. Adds 10 ms of delay."
                    selected: page.mode === 1
                    onClicked: backend.setParam("suppressionMode", 1)
                }
            }
        }

        Card {
            Layout.fillHeight: true
            title: "Situation"
            subtitle: "Ready-made noise and tone settings. Your voice and processing profile are kept."
            icon: ""
            ChipRow {
                model: page.presetChips
                current: backend.presetModified ? "" : backend.activePreset
                onPicked: (key) => backend.applyPreset(key)
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Theme.textSecondary
                font.pixelSize: Theme.fontSmall
                text: {
                    const list = backend.presets
                    for (let i = 0; i < list.length; ++i)
                        if (list[i].name === backend.activePreset)
                            return (backend.presetModified ? "Based on " + list[i].name + " (adjusted). " : "") + list[i].description
                    return ""
                }
            }

            Expander {
                title: "Save your own"
                hint: "Keep the current settings under a name"
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    TextField {
                        id: presetName
                        Layout.fillWidth: true
                        implicitHeight: 36
                        placeholderText: "Name, e.g. Office"
                        color: Theme.text
                        placeholderTextColor: Theme.textDisabled
                        font.pixelSize: Theme.fontBody
                        maximumLength: 64
                        leftPadding: 12
                        Accessible.name: "Name for your own situation"
                        background: Rectangle {
                            radius: Theme.radiusSmall
                            color: Theme.background
                            border.color: presetName.activeFocus ? Theme.accent : Theme.borderStrong
                        }
                    }
                    VsButton {
                        text: "Save"
                        primary: true
                        enabled: presetName.text.trim().length > 0
                        onClicked: {
                            backend.saveCustomPreset(presetName.text)
                            presetName.text = ""
                        }
                    }
                }
                VsButton {
                    text: "Delete \"" + backend.activePreset + "\""
                    danger: true
                    visible: {
                        const list = backend.presets
                        for (let i = 0; i < list.length; ++i)
                            if (list[i].name === backend.activePreset) return !list[i].builtIn
                        return false
                    }
                    onClicked: deleteConfirm.open()
                }
            }
        }
    }

    Card {
        title: "Fine control"
        subtitle: "Most people never need these - the level above sets them for you"
        icon: ""
        iconColor: Theme.textSecondary
        opacity: page.stageOn ? 1.0 : 0.6

        Expander {
            title: "Noise suppressor"
            hint: !page.suppressionOn ? "Off" : (page.features.suppressor === true ? "Running" : "On")
                  + ", strength " + Math.round(page.p.suppressionStrength) + " %"
            divider: false
            ParamSwitch {
                paramKey: "suppressionEnabled"
                description: "Off passes your voice through unprocessed (the gate still applies). Off also unloads the "
                             + "AI work: no CPU is used."
            }
            ParamSlider { paramKey: "suppressionStrength"; enabled: page.suppressionOn }
        }

        Expander {
            title: "Noise gate"
            hint: !page.gateOn ? "Off"
                  : backend.engineRunning && page.features.gate === true
                    ? "Turning down between words by " + Theme.signed(backend.gateReductionDb, 0, "dB") + " now" : "On"
            ParamSwitch { paramKey: "gateEnabled"; description: "Turns down the sound between words; opens instantly when you speak" }
            ParamSlider { paramKey: "gateThresholdDb"; enabled: page.gateOn }
            ParamSlider { paramKey: "gateRangeDb"; enabled: page.gateOn }
            ParamSlider { paramKey: "gateRatio"; enabled: page.gateOn }
            ParamSlider { paramKey: "gateAttackMs"; enabled: page.gateOn }
            ParamSlider { paramKey: "gateHoldMs"; enabled: page.gateOn }
            ParamSlider { paramKey: "gateReleaseMs"; enabled: page.gateOn }
            ParamSwitch {
                paramKey: "gateUseVad"
                description: "Keeps the gate open whenever the AI hears speech, even soft speech"
                enabled: page.gateOn
            }
        }

        LinkText {
            text: "Rumble filter and click remover are on the Input tab"
            onClicked: page.openPage("voice/input")
        }
    }

    ConfirmDialog {
        id: deleteConfirm
        title: "Delete \"" + backend.activePreset + "\"?"
        text: "Your own situation is removed. The built-in ones and your recorded voice are not affected."
        confirmText: "Delete"
        danger: true
        onAccepted: backend.deleteCustomPreset(backend.activePreset)
    }
}
