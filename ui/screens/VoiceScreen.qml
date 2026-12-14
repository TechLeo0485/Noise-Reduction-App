import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Voice: one tab per processing stage, in the order the engine runs them (VoiceProcessingChain::process):
// input -> voice isolation -> noise removal -> stabilizer -> voice effects -> output. The tab bar doubles as a
// compact view of the signal chain, with each stage's real state from EngineController.stages.
Item {
    id: root

    signal openPage(string key)
    property string currentTab: "input"

    readonly property var tabs: [
        { key: "input",      title: "Input",           icon: "", stage: "input" },
        { key: "isolation",  title: "Voice isolation", icon: "", stage: "isolation" },
        { key: "noise",      title: "Noise removal",   icon: "", stage: "noise" },
        { key: "stabilizer", title: "Stabilizer",      icon: "", stage: "stabilizer" },
        { key: "effects",    title: "Voice effects",   icon: "", stage: "effects" },
        { key: "output",     title: "Output",          icon: "", stage: "output" }
    ]
    readonly property int index: {
        for (let i = 0; i < tabs.length; ++i)
            if (tabs[i].key === currentTab) return i
        return 0
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        InnerTabBar {
            Layout.leftMargin: Theme.pageMargin
            Layout.rightMargin: Theme.pageMargin
            Layout.topMargin: 12
            chain: true
            model: root.tabs
            currentKey: root.currentTab
            onPicked: (key) => root.currentTab = key
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.index

            InputTab { onOpenPage: (key) => root.openPage(key) }
            IsolationTab { onOpenPage: (key) => root.openPage(key) }
            NoiseTab { onOpenPage: (key) => root.openPage(key) }
            StabilizerTab { onOpenPage: (key) => root.openPage(key) }
            EffectsTab { onOpenPage: (key) => root.openPage(key) }
            OutputTab { onOpenPage: (key) => root.openPage(key) }
        }
    }
}
