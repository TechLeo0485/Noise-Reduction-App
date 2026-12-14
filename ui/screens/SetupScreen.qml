import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup: devices, performance, general settings, keyboard shortcuts, updates and diagnostics - one tab each.
Item {
    id: root

    signal openPage(string key)
    property string currentTab: "devices"

    readonly property var tabs: [
        { key: "devices",     title: "Devices",     icon: "" },
        { key: "performance", title: "Performance", icon: "" },
        { key: "general",     title: "General",     icon: "" },
        { key: "shortcuts",   title: "Shortcuts",   icon: "" },
        { key: "updates",     title: "Updates",     icon: "" },
        { key: "diagnostics", title: "Diagnostics", icon: "" }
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
            model: root.tabs
            currentKey: root.currentTab
            onPicked: (key) => root.currentTab = key
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.index

            DevicesTab { onOpenPage: (key) => root.openPage(key) }
            PerformanceTab { onOpenPage: (key) => root.openPage(key) }
            GeneralTab { onOpenPage: (key) => root.openPage(key) }
            ShortcutsTab {}
            UpdatesTab {}
            DiagnosticsTab { onOpenPage: (key) => root.openPage(key) }
        }
    }
}
