import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup > Diagnostics: engine health and timing, streams, isolation counters, logging and the diagnostics report
// (copy or save to a file). Reports contain settings and device names only, never audio.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var s: backend.stats
    readonly property var logLevels: [
        { id: "0", name: "Debug" }, { id: "1", name: "Info" }, { id: "2", name: "Warnings" },
        { id: "3", name: "Errors only" }, { id: "4", name: "Off" }
    ]
    property string savedPath

    function count(v) { return v !== undefined ? String(v) : "n/a" }
    function us(v) { return Theme.fmt(v, 0, "µs") }

    // ---- Report ---------------------------------------------------------------------------------------
    Card {
        title: "Diagnostics report"
        subtitle: "For troubleshooting or a support request. Settings, devices and measurements only - never audio."
        icon: ""
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            VsButton {
                text: copied.running ? "Copied" : "Copy to clipboard"
                primary: true
                onClicked: {
                    backend.copyToClipboard(backend.diagnosticsReport())
                    copied.restart()
                }
                Timer { id: copied; interval: 1500 }
            }
            VsButton {
                text: "Save to file"
                onClicked: page.savedPath = backend.saveDiagnosticsReport()
            }
            VsButton { text: "Open log folder"; onClicked: backend.openLogFolder() }
            Item { Layout.fillWidth: true }
            LinkText { text: "User guide"; onClicked: page.openPage("help") }
        }
        Text {
            Layout.fillWidth: true
            visible: page.savedPath !== ""
            wrapMode: Text.WrapAnywhere
            color: Theme.success
            font.pixelSize: Theme.fontSmall
            text: "Saved: " + page.savedPath
        }
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Engine health"
            subtitle: page.s.running === true ? "Since the timing window was last reset" : "Shown while audio runs"
            icon: ""
            StatRow {
                label: "Health"
                value: page.s.healthState === "good" ? "Good" : page.s.healthState === "fair" ? "Fair (recent dropouts)"
                       : page.s.healthState === "poor" ? "Poor (frequent dropouts)" : "Stopped"
                valueColor: page.s.healthState === "good" ? Theme.success : page.s.healthState === "stopped"
                            || page.s.healthState === undefined ? Theme.textSecondary : Theme.warning
            }
            StatRow { label: "Chain time P50 / P95 / P99"; value: Theme.fmt(page.s.frameP50Us, 0, "") + " / " + Theme.fmt(page.s.frameP95Us, 0, "") + " / " + page.us(page.s.frameP99Us); monospace: true }
            StatRow { label: "Chain time max"; value: page.us(page.s.frameMaxUs); monospace: true }
            StatRow { label: "Audio callback P95 / P99 / max"; value: Theme.fmt(page.s.callbackP95Us, 0, "") + " / " + Theme.fmt(page.s.callbackP99Us, 0, "") + " / " + page.us(page.s.callbackMaxUs); monospace: true }
            StatRow { label: "Share of 10 ms real-time budget"; value: Theme.fmt(page.s.cpuLoadOfFrameBudget, 1, "%"); monospace: true }
            StatRow { label: "Deadline misses"; value: page.count(page.s.deadlineMisses); monospace: true; valueColor: page.s.deadlineMisses > 0 ? Theme.warning : Theme.text }
            StatRow { label: "Output underruns (dropouts)"; value: page.count(page.s.outputUnderruns); monospace: true; valueColor: page.s.outputUnderruns > 0 ? Theme.warning : Theme.text }
            StatRow { label: "Capture glitches (device reported)"; value: page.count(page.s.captureGlitches); monospace: true }
            StatRow { label: "Repaired invalid samples"; value: page.count(page.s.nonFiniteRepairs); monospace: true }
            StatRow { label: "Engine starts this session"; value: page.count(page.s.restartCount); monospace: true }
            StatRow { label: "Last error"; value: backend.engineError !== "" ? backend.engineError : "None"; valueColor: backend.engineError !== "" ? Theme.warning : Theme.text }
            VsButton { text: "Reset timing window"; onClicked: backend.resetStatistics() }
        }

        Card {
            Layout.fillHeight: true
            title: "Streams and latency"
            subtitle: "Estimated total " + Theme.fmt(page.s.latencyEstimatedTotalMs, 1, "ms") + " (excl. drivers / cable)"
            icon: ""
            StatRow {
                label: "Microphone"
                value: backend.streamInfo.capture && backend.streamInfo.capture.running
                       ? backend.streamInfo.capture.format + ", " + backend.streamInfo.capture.periodMs + " / "
                         + backend.streamInfo.capture.bufferMs + " ms" : "-"
                monospace: true
            }
            StatRow {
                label: "Output"
                value: backend.streamInfo.output && backend.streamInfo.output.running
                       ? backend.streamInfo.output.format + ", " + backend.streamInfo.output.periodMs + " / "
                         + backend.streamInfo.output.bufferMs + " ms" : "-"
                monospace: true
            }
            StatRow { label: "Resampled to 48 kHz"; value: backend.streamInfo.captureResampling ? "Yes" : "No (native 48 kHz)" }
            StatRow { label: "Capture device period"; value: Theme.fmt(page.s.latencyCapturePeriodMs, 2, "ms"); monospace: true }
            StatRow { label: "10 ms framing (worst case)"; value: Theme.fmt(page.s.latencyFramingMs, 2, "ms"); monospace: true }
            StatRow { label: "Algorithmic (active stages)"; value: Theme.fmt(page.s.latencyAlgorithmicMs, 2, "ms"); monospace: true }
            StatRow { label: "Processing execution (P50)"; value: Theme.fmt(page.s.latencyProcessingMs, 2, "ms"); monospace: true }
            StatRow { label: "Resampling filters"; value: Theme.fmt(page.s.latencyResamplerMs, 2, "ms"); monospace: true }
            StatRow { label: "Jitter buffer (measured fill)"; value: Theme.fmt(page.s.latencyJitterBufferMs, 2, "ms"); monospace: true }
            StatRow { label: "Render queue (measured)"; value: Theme.fmt(page.s.latencyRenderQueueMs, 2, "ms"); monospace: true }
            StatRow { label: "Virtual microphone (estimate)"; value: "25 ms"; monospace: true }
            StatRow { label: "Limit for voice isolation"; value: Theme.fmt(page.s.isolationMaxMs, 0, "ms"); monospace: true }
            StatRow {
                label: "Total incl. virtual microphone (limit " + Theme.latencyBudgetMs + " ms)"
                value: Theme.fmt(page.s.latencyWithVirtualMicMs, 1, "ms")
                valueColor: Theme.accent
                monospace: true
            }
        }
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Voice isolation"
            subtitle: page.s.isolationEnabled === true ? "Counters since isolation started" : "Off - no model runs"
            icon: ""
            StatRow { label: "Inference avg / P99 / max"; value: Theme.fmt(page.s.isolationInferenceAvgMs, 1, "") + " / " + Theme.fmt(page.s.isolationInferenceP99Ms, 1, "") + " / " + Theme.fmt(page.s.isolationInferenceMaxMs, 1, "ms"); monospace: true }
            StatRow { label: "Added delay"; value: Theme.fmt(page.s.isolationLatencyMs, 1, "ms"); monospace: true }
            StatRow { label: "Isolated / silenced frames"; value: page.count(page.s.isolationIsolatedFrames) + " / " + page.count(page.s.isolationSilencedFrames); monospace: true }
            StatRow { label: "Underruns / overruns"; value: page.count(page.s.isolationUnderruns) + " / " + page.count(page.s.isolationOverruns); monospace: true }
            StatRow { label: "Model failures"; value: page.count(page.s.isolationModelFailures); monospace: true; valueColor: page.s.isolationModelFailures > 0 ? Theme.warning : Theme.text }
        }

        Card {
            Layout.fillHeight: true
            title: "Logging"
            subtitle: "Log level and file"
            icon: ""
            VsComboBox {
                Layout.fillWidth: true
                model: page.logLevels
                currentId: String(backend.logLevel)
                onPicked: (id) => backend.logLevel = parseInt(id)
            }
            StatRow { label: "Log file"; value: backend.logFilePath; monospace: true }
        }
    }
}
