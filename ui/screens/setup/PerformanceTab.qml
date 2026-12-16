import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup > Performance: processing profile (which stages run and how big the buffers are), live resource use,
// where the delay comes from, the processor for voice isolation and the audio buffers.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var s: backend.stats
    readonly property var iso: backend.isolation
    readonly property var cpu: backend.hardware.cpu
    readonly property var trials: iso.trials !== undefined ? iso.trials : []
    readonly property var bufferModes: [
        { id: "0", name: "Low latency (smallest device buffers)" },
        { id: "1", name: "Default (Windows engine period, usually 10 ms)" },
        { id: "2", name: "Safe (larger buffer for Bluetooth / unstable drivers)" }
    ]

    function ms(v) { return v !== undefined && v >= 0 ? Theme.fmt(v, 1, "ms") : "-" }

    // ---- Profile --------------------------------------------------------------------------------------
    Card {
        title: "Processing profile"
        subtitle: "Which stages run and how much buffering is used. Changing a setting yourself switches to Custom. "
                  + "Your voice, situation and recorded voice are not changed."
        icon: ""

        GridLayout {
            Layout.fillWidth: true
            columns: page.availableWidth > 1100 ? 5 : page.wide ? 3 : 1
            columnSpacing: 12
            rowSpacing: 12
            uniformCellWidths: true
            Repeater {
                model: backend.performanceModes
                ModeTile {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: modelData.label
                    description: modelData.description
                    badge: modelData.key === "balanced" ? "RECOMMENDED"
                           : modelData.key === "custom" ? "" : "~" + modelData.targetMs + " ms buffer"
                    selected: backend.performanceMode === modelData.key
                    onClicked: profiles.choose(modelData.key)
                }
            }
        }
    }

    // ---- Live -----------------------------------------------------------------------------------------
    CardGrid {
        wide: page.wide

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.spacing

            Card {
                title: "Resource use now"
                subtitle: "VoiceStudio only, measured live (GPU every 2 s)"
                icon: ""
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8
                    uniformCellWidths: true
                    MetricTile {
                        label: "CPU"
                        value: page.s.processCpuPercent >= 0 ? Theme.fmt(page.s.processCpuPercent, 1, "%") : ""
                        caption: "of all cores"
                    }
                    MetricTile {
                        label: "GPU"
                        value: page.s.processGpuPercent >= 0 ? Theme.fmt(page.s.processGpuPercent, 1, "%") : ""
                        caption: "busiest engine"
                        missingText: page.s.gpuCountersAvailable === true ? "Measuring..." : "Not reported by Windows"
                    }
                    MetricTile {
                        label: "Memory"
                        value: page.s.workingSetMb > 0 ? Theme.fmt(page.s.workingSetMb, 0, "MB") : ""
                        caption: "working set"
                    }
                    MetricTile {
                        label: "Real-time budget"
                        value: page.s.cpuLoadOfFrameBudget >= 0 && page.s.running === true
                               ? Theme.fmt(page.s.cpuLoadOfFrameBudget, 1, "%") : ""
                        caption: "of each 10 ms frame"
                        tone: page.s.cpuLoadOfFrameBudget > 70 ? Theme.warning : Theme.text
                        missingText: "While audio runs"
                    }
                }
                StatRow {
                    label: "Dropouts in the last minute"
                    value: String(page.s.dropoutsLastMinute !== undefined ? page.s.dropoutsLastMinute : 0)
                    valueColor: page.s.dropoutsLastMinute > 0 ? Theme.warning : Theme.text
                    monospace: true
                }
            }

            Card {
                Layout.fillHeight: true
                title: "This computer"
                icon: ""
                iconColor: Theme.textSecondary
                StatRow { label: "CPU"; value: page.cpu.brand !== "" ? page.cpu.brand : page.cpu.vendor }
                StatRow { label: "Cores / threads"; value: page.cpu.physicalCores + " / " + page.cpu.logicalProcessors }
                StatRow { label: "Memory (available / total)"; value: page.cpu.availableMemoryGb + " / " + page.cpu.totalMemoryGb + " GB" }
                Repeater {
                    model: backend.hardware.gpus
                    StatRow {
                        required property var modelData
                        label: modelData.kind === "npu" ? "NPU" : modelData.kind === "integrated" ? "Integrated graphics" : "Graphics card"
                        value: modelData.name + (modelData.dedicatedMemoryMb >= 256
                                                 ? " (" + Math.round(modelData.dedicatedMemoryMb / 1024) + " GB)" : "")
                    }
                }
                StatRow {
                    visible: backend.hardware.ignoredAdapters !== undefined && backend.hardware.ignoredAdapters.length > 0
                    label: "Not used"
                    value: backend.hardware.ignoredAdapters !== undefined ? backend.hardware.ignoredAdapters.join("; ") : ""
                }
            }
        }

        Card {
            Layout.fillHeight: true
            title: "Where the delay comes from"
            subtitle: "Total limited to " + Theme.latencyBudgetMs + " ms. Bypassed stages add nothing."
            icon: ""
            LatencyMeter {}
            StatRow { label: "Input (click remover)"; value: page.ms(page.s.latencyInputMs); monospace: true }
            StatRow { label: "Voice isolation"; value: page.ms(page.s.isolationLatencyMs); monospace: true }
            StatRow { label: "Noise removal"; value: page.ms(page.s.latencyNoiseMs); monospace: true }
            StatRow { label: "Voice effects (character)"; value: page.ms(page.s.latencyEffectsMs); monospace: true }
            StatRow { label: "Buffers, framing, resampling and processing"; value: page.ms(page.s.latencyEstimatedTotalMs - page.s.latencyAlgorithmicMs); monospace: true }
            StatRow { label: "Virtual microphone (estimate)"; value: "25 ms"; monospace: true }
            StatRow {
                label: "Total"
                value: page.ms(page.s.latencyWithVirtualMicMs)
                valueColor: Theme.accent
                monospace: true
            }
        }
    }

    // ---- Processor ------------------------------------------------------------------------------------
    Card {
        title: "Processor for voice isolation"
        subtitle: page.iso.processorName !== undefined && page.iso.processorName !== ""
                  ? "Runs on " + page.iso.processorName + (backend.selectedBackend === "auto" ? " (automatic)" : "")
                  : (backend.selectedBackend === "auto" ? "Automatic" : "")
        icon: ""
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.textSecondary
            font.pixelSize: Theme.fontSmall
            text: "Only voice isolation uses it; noise removal and effects always run on the CPU. A graphics card is not "
                  + "always faster for live voice - Automatic measures and picks the lowest delay. If you choose a "
                  + "graphics card that turns out slower than the CPU, the CPU is used so the delay stays low. A change "
                  + "is measured right away (about 10 seconds). While isolation is off, no model runs on any processor."
        }
        GridLayout {
            Layout.fillWidth: true
            // No half-empty row for three processors (the usual automatic, CPU and one graphics card).
            columns: !page.wide ? 1 : backend.hardware.backends.length % 3 === 0 ? 3 : 2
            columnSpacing: 12
            rowSpacing: 12
            Repeater {
                model: backend.hardware.backends
                ModeTile {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    title: modelData.name
                    description: modelData.detail
                    badge: modelData.kind === "auto" ? "RECOMMENDED" : ""
                    available: modelData.available
                    selected: backend.selectedBackend === modelData.id
                    onClicked: backend.selectedBackend = modelData.id
                }
            }
        }
        Expander {
            visible: page.trials.length > 0
            title: "Measured on this PC"
            hint: page.trials.length + (page.trials.length === 1 ? " processor" : " processors")
            Repeater {
                model: page.trials
                StatRow {
                    required property var modelData
                    label: modelData.name
                    value: modelData.error !== "" ? "Cannot run: " + modelData.error
                           : modelData.chunkMs + " ms steps, " + Theme.fmt(modelData.p50Ms, 1, "ms") + " each"
                             + (modelData.realTime ? " - keeps up" : " - too slow")
                    valueColor: modelData.error !== "" || !modelData.realTime ? Theme.warning : Theme.text
                }
            }
        }
    }

    // ---- Buffers --------------------------------------------------------------------------------------
    Card {
        title: "Audio buffers and recovery"
        subtitle: "Changes restart the streams (about 100 ms of silence) and switch the profile to Custom"
        icon: ""
        iconColor: Theme.textSecondary
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Text { text: "Device buffer mode"; color: Theme.text; font.pixelSize: Theme.fontBody }
            VsComboBox {
                Layout.fillWidth: true
                model: page.bufferModes
                currentId: String(backend.bufferMode)
                onPicked: (id) => backend.bufferMode = parseInt(id)
            }
        }
        VsSlider {
            label: "Jitter buffer target"
            unit: "ms"
            from: 2
            to: 60
            stepSize: 1
            decimals: 0
            value: backend.outputTargetMs
            onMoved: (v) => backend.outputTargetMs = v
        }
        StatRow {
            label: "Effective target"
            value: backend.streamInfo.outputTargetMs > 0 ? backend.streamInfo.outputTargetMs + " ms" : "-"
            monospace: true
        }
        VsButton { text: "Restart audio engine"; onClicked: backend.restartEngine() }
    }

    ProfileSwitcher { id: profiles }
}
