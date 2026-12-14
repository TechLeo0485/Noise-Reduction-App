import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Stage 2 - Voice isolation (VoxLock): keeps your voice and removes other people's. Strict: when it is on but
// cannot run, the microphone is silenced (fail-closed). Off: no model runs at all.
ScreenPage {
    id: page

    signal openPage(string key)

    readonly property var iso: backend.isolation

    StageHeader {
        title: "Voice isolation"
        purpose: "Removes other people's voices using a recording of yours. If it cannot run while on, your "
                 + "microphone is silenced instead - other voices are never passed through."
        icon: ""
        stageKey: "isolation"
        switchKey: "isolationEnabled"
        switchEnabled: page.iso.available === true
    }

    CardGrid {
        wide: page.wide

        VoiceIsolationCard { Layout.fillHeight: true; showSwitch: false }

        VoiceRecorderCard { Layout.fillHeight: true }
    }

    IsolationModelPicker { wide: page.wide }

    LinkText {
        text: "Processor used for isolation and its measured speed"
        onClicked: page.openPage("setup/performance")
    }
}
