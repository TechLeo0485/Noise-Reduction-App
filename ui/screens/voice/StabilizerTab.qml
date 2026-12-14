import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Stage 4 - Stabilizer: evens out level and proximity bass so the voice sounds the same at any distance,
// before the voice effects. Adds no delay.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property bool on: backend.params.stabilizerEnabled === true

    StageHeader {
        title: "Stabilizer"
        purpose: "Same level and tone whether you lean in or sit back. Runs before the voice effects, so a changed "
                 + "voice also sounds the same at any distance. Adds no delay."
        icon: ""
        stageKey: "stabilizer"
        switchKey: "stabilizerEnabled"
        resetStage: "stabilizer"
        resetText: "The stabilizer goes back to its default (on)."
    }

    Card {
        title: "What it is doing now"
        subtitle: page.on ? (backend.engineRunning ? "Live corrections" : "Shown while audio runs")
                          : "Bypassed - no CPU used"
        icon: ""
        opacity: page.on ? 1.0 : 0.6

        StabilizerReadout { visible: page.on && backend.engineRunning }
        Text {
            Layout.fillWidth: true
            visible: !page.on || !backend.engineRunning
            wrapMode: Text.WordWrap
            color: Theme.textSecondary
            font.pixelSize: Theme.fontSmall
            text: page.on ? "Start audio to see how much the stabilizer lifts or lowers your level."
                          : "Switch the stabilizer on to hold your level and tone steady."
        }
    }
}
