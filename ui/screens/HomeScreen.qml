import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Home: one dashboard for everyday use, no inner tabs. Is it working, how do I sound, the switches people change
// most, my voice profile, testing, devices and a compact performance overview. Every control here sets the same
// engine parameter as the matching Voice / Setup control (there is no separate Home state).
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var su: backend.setup
    readonly property var s: backend.stats
    readonly property var iso: backend.isolation
    readonly property bool allOk: su.allOk === true
    readonly property bool muted: backend.params.masterMute === true
    readonly property bool dense: height < 800     // short window: tighter cards so Home still fits without scrolling
    readonly property int columns: availableWidth > 820 ? 3 : availableWidth > 560 ? 2 : 1
    readonly property color heroTone: !backend.engineEnabled ? Theme.textSecondary
                                      : page.muted ? Theme.danger
                                      : backend.engineState === "Error" ? Theme.danger
                                      : page.allOk && backend.engineRunning ? Theme.success : Theme.warning

    function voiceLabel() {
        for (const v of backend.voiceLooks)
            if (v.key === backend.voiceLook) return v.label
        return "Custom voice"
    }

    // ---- Status strip ------------------------------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroRow.implicitHeight + 16
        radius: Theme.radius
        color: Theme.surface
        border.color: Qt.rgba(page.heroTone.r, page.heroTone.g, page.heroTone.b, 0.35)

        Rectangle { // tinted wash on the left
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(page.heroTone.r, page.heroTone.g, page.heroTone.b, 0.12) }
                GradientStop { position: 0.5; color: "transparent" }
            }
        }

        RowLayout {
            id: heroRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 14

            Rectangle {
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: Theme.mutedFor(page.heroTone)
                border.color: Qt.rgba(page.heroTone.r, page.heroTone.g, page.heroTone.b, 0.5)
                Text {
                    anchors.centerIn: parent
                    text: !backend.engineEnabled ? "" : page.muted ? ""
                          : page.allOk && backend.engineRunning ? "" : ""
                    font.family: Theme.iconFont
                    font.pixelSize: 17
                    color: page.heroTone
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: !backend.engineEnabled ? "VoiceStudio is turned off"
                          : page.muted ? "Your microphone is muted"
                          : backend.engineState === "Error" ? "The audio engine has a problem"
                          : !backend.engineRunning ? "Starting your audio..."
                          : page.allOk ? "You're live" : "Let's finish setting up"
                    color: Theme.text
                    font.pixelSize: 16
                    font.weight: Font.Bold
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    textFormat: Text.StyledText
                    text: !backend.engineEnabled ? "Nothing is sent to your calls until you turn processing on."
                          : page.muted ? "Nobody hears you. Unmute to talk again."
                          : backend.engineState === "Error" ? backend.engineMessage
                          : page.allOk ? "In Discord, Zoom, Teams, Meet or your game, choose <b><font color='#ECEEF4'>"
                                         + page.su.appMicName + "</font></b> as your microphone."
                          : "Follow the steps below - it takes less than a minute."
                }
            }
            VsButton {
                visible: !backend.engineEnabled
                text: "Turn on"
                iconText: ""
                primary: true
                onClicked: backend.engineEnabled = true
            }
            VsButton {
                visible: backend.engineEnabled && page.muted
                text: "Unmute"
                primary: true
                onClicked: backend.setParam("masterMute", false)
            }
            VsButton {
                visible: backend.engineEnabled && backend.engineState === "Error"
                text: "Diagnostics"
                onClicked: page.openPage("setup/diagnostics")
            }
        }
    }

    // ---- Setup checklist (only while something is missing) ------------------------------------
    Card {
        contentSpacing: page.dense ? 12 : 16
        visible: !page.allOk && backend.engineEnabled
        title: "Setup checklist"
        subtitle: "Each step fixes itself with one click"
        icon: ""
        iconColor: Theme.warning

        ChecklistItem {
            status: page.su.micOk ? "ok" : (page.su.micActive || backend.engineEnabled ? "problem" : "pending")
            title: page.su.micOk ? "Microphone: " + page.su.micName
                   : page.su.micIsVirtual ? "A virtual device is selected instead of your microphone"
                   : "No microphone is active"
            detail: page.su.micOk ? "This is the microphone VoiceStudio listens to."
                    : page.su.micIsVirtual ? "\"" + page.su.micName + "\" is not a real microphone, so nothing you say reaches VoiceStudio."
                    : page.su.hasPhysicalMic ? "Choose your microphone to continue."
                    : "Connect a microphone (USB, headset or built-in)."
            actionText: !page.su.micOk && page.su.hasPhysicalMic && backend.engineEnabled
                        ? "Use " + page.su.suggestedMicName : ""
            onActionClicked: backend.fixMicrophone()
        }
        ChecklistItem {
            status: page.su.cableInstalled ? "ok" : "problem"
            title: page.su.cableInstalled ? "Virtual microphone found" : "No virtual microphone found"
            detail: page.su.cableInstalled ? "This is how other apps receive your voice."
                    : page.su.virtualMic !== undefined && page.su.virtualMic !== "notInstalled"
                      ? "The VoiceStudio Virtual Microphone is installed but not working yet - Setup explains why."
                    : "Install VB-CABLE (free) and restart your PC, or mark your own virtual microphone in Setup."
            actionText: page.su.cableInstalled ? "" : "Open Setup"
            onActionClicked: page.openPage("setup/devices")
        }
        ChecklistItem {
            status: !page.su.cableInstalled ? "pending" : page.su.outputOk ? "ok" : "problem"
            title: page.su.outputOk ? "Sending your voice to the virtual microphone"
                   : page.su.outputName !== "" ? "Your voice is going to \"" + page.su.outputName + "\""
                   : "Your voice is not being sent anywhere"
            detail: page.su.outputOk ? "In your call app, pick the virtual microphone as your microphone."
                    : page.su.outputName !== "" ? "That is a speaker, so other apps cannot hear you. Send it to the virtual microphone instead."
                    : "Other apps cannot hear you yet."
            actionText: !page.su.outputOk && page.su.canFixOutput ? "Fix it" : ""
            onActionClicked: backend.fixOutput()
        }
        ChecklistItem {
            status: page.su.heard ? "ok" : "pending"
            title: page.su.heard ? "We can hear you" : "Say something to test your microphone"
            detail: page.su.heard ? "Your microphone level is good."
                    : "The \"Microphone\" meter below should move when you speak."
        }
    }

    // ---- Live audio, processing, voice profile ------------------------------------------------------
    GridLayout {
        Layout.fillWidth: true
        columns: page.columns
        columnSpacing: Theme.spacing
        rowSpacing: Theme.spacing
        uniformCellWidths: true

        Card {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            title: "Live audio"
            subtitle: backend.engineRunning ? "Talk normally and aim for \"Good\"" : "Shown while audio runs"
            icon: ""
            actions: LinkText { text: "Input"; onClicked: page.openPage("voice/input") }

            LevelMeter { label: "Microphone"; levelDb: backend.inputLevelDb }
            LevelMeter { label: "What others hear"; levelDb: backend.outputLevelDb }
            VsSlider {
                label: "Microphone volume"
                unit: "dB"
                from: -24
                to: 24
                stepSize: 0.5
                value: backend.params.inputGainDb !== undefined ? backend.params.inputGainDb : 0
                onMoved: (v) => backend.setParam("inputGainDb", v)
            }
        }

        Card {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            title: "Processing"
            subtitle: "Turn off what you do not need"
            icon: ""

            QuickStageRow {
                icon: ""
                title: "Noise removal"
                stageKey: "noise"
                switchKey: "noiseRemovalEnabled"
                onOpen: page.openPage("voice/noise")
            }
            NoiseLevelPicker {
                visible: backend.params.noiseRemovalEnabled === true
                compact: true
                Layout.leftMargin: page.availableWidth > 1000 ? 40 : 0 // narrow cards: all the room for the labels
            }
            QuickStageRow {
                icon: ""
                title: "Voice isolation"
                stageKey: "isolation"
                switchKey: "isolationEnabled"
                // Without a recorded voice, switching on would only silence the microphone: record first.
                switchEnabled: page.iso.available === true && page.iso.enrolled === true
                detail: page.iso.enrolled !== true && backend.params.isolationEnabled !== true
                        ? "Record your voice once to use it" : ""
                onOpen: page.openPage("voice/isolation")
            }
            QuickStageRow {
                icon: ""
                title: "Stabilizer"
                stageKey: "stabilizer"
                switchKey: "stabilizerEnabled"
                onOpen: page.openPage("voice/stabilizer")
            }
            QuickStageRow {
                icon: ""
                title: "Voice effects"
                stageKey: "effects"
                switchKey: "effectsEnabled"
                onOpen: page.openPage("voice/effects")
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    text: "Performance"
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                }
                VsComboBox {
                    Layout.fillWidth: true
                    implicitHeight: Theme.controlHeight
                    model: {
                        const out = []
                        for (const p of backend.performanceModes)
                            out.push({ id: p.key, name: p.label })
                        return out
                    }
                    currentId: backend.performanceMode
                    onPicked: (id) => profiles.choose(id)
                }
            }
        }

        Card {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            title: "Voice profile"
            subtitle: "Your situation and how you sound"
            icon: ""

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text { text: "Situation"; color: Theme.textSecondary; font.pixelSize: Theme.fontSmall }
                VsComboBox {
                    Layout.fillWidth: true
                    implicitHeight: Theme.controlHeight
                    model: {
                        const out = []
                        for (const p of backend.presets)
                            out.push({ id: p.name, name: p.name + (p.builtIn ? "" : "  (yours)") })
                        return out
                    }
                    currentId: backend.activePreset
                    displayText: backend.activePreset + (backend.presetModified ? " (adjusted)" : "")
                    onPicked: (id) => backend.applyPreset(id)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text { text: "Voice"; color: Theme.textSecondary; font.pixelSize: Theme.fontSmall }
                VsComboBox {
                    Layout.fillWidth: true
                    implicitHeight: Theme.controlHeight
                    model: {
                        const out = []
                        for (const v of backend.voiceLooks)
                            out.push({ id: v.key, name: v.label + (v.custom ? "  (yours)" : "") })
                        return out
                    }
                    currentId: backend.voiceLook
                    placeholder: "Custom voice"
                    onPicked: (id) => backend.applyVoiceLook(id)
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: activeText.implicitHeight + 16
                radius: Theme.radiusSmall
                color: Theme.surfaceRaised
                Text {
                    id: activeText
                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.leftMargin: 12
                    wrapMode: Text.WordWrap
                    textFormat: Text.StyledText
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    text: "Active: <b><font color='#ECEEF4'>" + backend.activePreset
                          + (backend.presetModified ? " (adjusted)" : "") + "</font></b> with <b><font color='#ECEEF4'>"
                          + page.voiceLabel() + "</font></b> voice"
                          + (backend.params.effectsEnabled !== true ? " - voice effects are bypassed" : "")
                }
            }
            Item { Layout.fillHeight: true }
            LinkText { text: "Fine-tune voice effects"; onClicked: page.openPage("voice/effects") }
        }
    }

    // ---- Test, devices, performance -------------------------------------------------------------------
    GridLayout {
        Layout.fillWidth: true
        columns: page.columns
        columnSpacing: Theme.spacing
        rowSpacing: Theme.spacing
        uniformCellWidths: true

        HearYourselfCard {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            onOpenPage: (key) => page.openPage(key)
        }

        Card {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            title: "Devices"
            subtitle: page.allOk ? "Everything is connected" : "Something needs attention"
            icon: ""
            iconColor: page.allOk ? Theme.accent : Theme.warning
            actions: LinkText { text: "Setup"; onClicked: page.openPage("setup/devices") }

            DeviceStatusRow {
                label: "Microphone"
                name: page.su.micName !== undefined && page.su.micName !== "" ? page.su.micName : "None active"
                ok: page.su.micOk === true
            }
            DeviceStatusRow {
                label: "Virtual microphone"
                name: page.su.outputOk === true ? page.su.outputName
                      : page.su.cableInstalled === true ? "Not selected" : "Not installed"
                ok: page.su.outputOk === true
            }
            DeviceStatusRow {
                label: "Monitoring"
                name: !backend.monitorEnabled ? "Off"
                      : backend.streamInfo.monitorName !== undefined && backend.streamInfo.monitorName !== ""
                        ? backend.streamInfo.monitorName : "Windows default output"
                ok: !backend.monitorEnabled || (backend.streamInfo.monitorError || "") === ""
                neutral: !backend.monitorEnabled
            }
        }

        Card {

            contentSpacing: page.dense ? 12 : 16
            Layout.fillHeight: true
            title: "Performance"
            subtitle: "VoiceStudio only, measured live"
            icon: ""
            actions: LinkText { text: "Details"; onClicked: page.openPage("setup/performance") }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8
                uniformCellWidths: true
                MetricTile {
                    dense: page.dense
                    label: "CPU"
                    value: page.s.processCpuPercent >= 0 ? Theme.fmt(page.s.processCpuPercent, 1, "%") : ""
                    tooltip: "VoiceStudio's share of all processor cores."
                }
                MetricTile {
                    dense: page.dense
                    label: "GPU"
                    value: page.s.processGpuPercent >= 0 ? Theme.fmt(page.s.processGpuPercent, 1, "%") : ""
                    missingText: page.s.gpuCountersAvailable === true ? "Measuring..." : "Not reported by Windows"
                    tooltip: "VoiceStudio's use of the busiest GPU engine (Windows GPU counters, as in Task Manager)."
                }
                MetricTile {
                    dense: page.dense
                    label: "Delay"
                    value: page.s.latencyWithVirtualMicMs > 0 ? Math.round(page.s.latencyWithVirtualMicMs) + " ms" : ""
                    source: "estimate"
                    missingText: "While audio runs"
                    tooltip: "Microphone to call app. Measured parts plus a 25 ms estimate for the virtual microphone."
                }
                MetricTile {
                    dense: page.dense
                    label: "Health"
                    value: page.s.healthState === "good" ? "Good" : page.s.healthState === "fair" ? "Fair"
                           : page.s.healthState === "poor" ? "Dropouts" : page.s.healthState === "stopped" ? "Stopped" : ""
                    tone: page.s.healthState === "good" ? Theme.success : page.s.healthState === "fair" ? Theme.warning
                          : page.s.healthState === "poor" ? Theme.danger : Theme.textSecondary
                    caption: (page.s.dropoutsLastMinute || 0) + " dropouts in the last minute"
                    missingText: "While audio runs"
                }
            }
        }
    }

    ProfileSwitcher { id: profiles }
}
