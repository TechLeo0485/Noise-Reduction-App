import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceStudio

ApplicationWindow {
    id: window

    width: 1240
    height: 820
    minimumWidth: 940
    minimumHeight: 640
    visible: false // shown from C++ (stays hidden when started with Windows into the tray)
    title: "VoiceStudio"
    color: Theme.background
    font.family: Theme.fontFamily

    // Three pages in the sidebar; Help is opened from the sidebar footer. Voice and Setup have inner tabs,
    // addressed as "voice/noise", "setup/devices", ...
    readonly property var pages: ({
        home:  { title: "Home",  icon: "", subtitle: "Everything you need for your calls, at a glance", index: 0 },
        voice: { title: "Voice", icon: "", subtitle: "Your voice from the microphone to the call, step by step", index: 1 },
        setup: { title: "Setup", icon: "", subtitle: "Devices, performance, shortcuts, updates and diagnostics", index: 2 },
        help:  { title: "Help & Support", icon: "", subtitle: "How to set up VoiceStudio and use it in your calls", index: 3 }
    })
    readonly property var navKeys: ["home", "voice", "setup"]
    // Keys of earlier versions (also used by C++): their content now lives in Voice tabs.
    readonly property var legacyKeys: ({ cleanup: "voice/noise", isolation: "voice/isolation" })

    property string currentKey: "home"
    readonly property var currentInfo: pages[currentKey] !== undefined ? pages[currentKey] : pages.home

    // Opens a page by key, optionally with a tab: "setup", "voice/isolation", "setup/performance", "help".
    function showPage(key) {
        let k = String(key)
        if (legacyKeys[k] !== undefined)
            k = legacyKeys[k]
        const parts = k.split("/")
        if (pages[parts[0]] === undefined)
            return
        if (parts.length > 1) {
            if (parts[0] === "voice") voiceScreen.currentTab = parts[1]
            else if (parts[0] === "setup") setupScreen.currentTab = parts[1]
        }
        currentKey = parts[0]
    }

    // Closing the window keeps VoiceStudio running in the tray (unless turned off in Setup > General).
    onClosing: (close) => {
        if (backend.trayAvailable && backend.closeToTray) {
            close.accepted = false
            window.hide()
            backend.notifyHiddenToTray()
        }
    }
    // Meters slow down while nobody can see them (see EngineController::uiVisible).
    function updateUiVisible() {
        backend.uiVisible = window.visible && window.visibility !== Window.Minimized && window.visibility !== Window.Hidden
    }
    onVisibilityChanged: updateUiVisible()
    onVisibleChanged: updateUiVisible()

    readonly property bool engineOn: backend.engineEnabled
    readonly property bool muted: backend.params.masterMute === true
    readonly property string engState: backend.engineState
    readonly property real delayMs: backend.stats.latencyWithVirtualMicMs !== undefined ? backend.stats.latencyWithVirtualMicMs : -1
    // Collapsed by choice, or automatically when the window is narrow.
    readonly property bool sidebarCollapsed: backend.sidebarCollapsed || width < 1000

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Sidebar ------------------------------------------------------------------
        Rectangle {
            id: sidebar
            Layout.preferredWidth: window.sidebarCollapsed ? Theme.sidebarCollapsedWidth : Theme.sidebarWidth
            Layout.fillHeight: true
            color: Theme.sidebar
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            Rectangle { // hairline to the content
                anchors.right: parent.right
                width: 1
                height: parent.height
                color: Theme.border
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: window.sidebarCollapsed ? 8 : 12
                anchors.topMargin: 16
                spacing: 3

                // Brand
                RowLayout {
                    spacing: 10
                    Layout.leftMargin: window.sidebarCollapsed ? 0 : 4
                    Layout.alignment: window.sidebarCollapsed ? Qt.AlignHCenter : Qt.AlignLeft
                    Layout.bottomMargin: 18
                    Image {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        source: "qrc:/icons/voicestudio.png"
                        sourceSize: Qt.size(128, 128) // decoded above display size: sharp on high-DPI screens
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }
                    Text {
                        visible: !window.sidebarCollapsed
                        text: "VoiceStudio"
                        color: Theme.text
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                }

                Repeater {
                    model: window.navKeys
                    NavButton {
                        required property string modelData
                        text: window.pages[modelData].title
                        icon: window.pages[modelData].icon
                        collapsed: window.sidebarCollapsed
                        active: window.currentKey === modelData
                        badge: modelData === "setup" && backend.setup.allOk !== true && window.engineOn ? "!" : ""
                        onClicked: window.currentKey = modelData
                    }
                }

                Item { Layout.fillHeight: true }

                NavButton {
                    text: "Help & Support"
                    icon: window.pages.help.icon
                    secondary: true
                    collapsed: window.sidebarCollapsed
                    active: window.currentKey === "help"
                    onClicked: window.currentKey = "help"
                }

                Rectangle { Layout.fillWidth: true; Layout.topMargin: 8; Layout.bottomMargin: 8; implicitHeight: 1; color: Theme.border }

                // Master power and microphone mute: always within reach.
                SidebarToggle {
                    collapsed: window.sidebarCollapsed
                    icon: ""
                    text: window.engineOn ? "Processing on" : "Processing off"
                    tooltip: window.engineOn ? "VoiceStudio is processing your voice. Click to turn it off."
                                             : "VoiceStudio is off: nothing is sent to your calls. Click to turn it on."
                    checked: window.engineOn
                    tone: Theme.accent
                    onClicked: backend.engineEnabled = !window.engineOn
                }
                SidebarToggle {
                    collapsed: window.sidebarCollapsed
                    icon: window.muted ? "" : ""
                    text: window.muted ? "Muted" : "Mute mic"
                    tooltip: window.muted ? "Nobody hears you. Click to unmute." : "Mute your microphone in every call."
                    checked: window.muted
                    tone: Theme.danger
                    onClicked: backend.setParam("masterMute", !window.muted)
                }

                NavButton {
                    Layout.topMargin: 6
                    secondary: true
                    collapsed: window.sidebarCollapsed
                    text: "Collapse"
                    icon: window.sidebarCollapsed ? "" : "" // chevron right / left
                    visible: window.width >= 1000 // narrow windows are collapsed anyway
                    onClicked: backend.sidebarCollapsed = !backend.sidebarCollapsed
                }
            }
        }

        // ---- Content -------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Header: page title, and live status on the right (fixed: pages scroll below it)
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pageMargin
                Layout.rightMargin: Theme.pageMargin
                Layout.topMargin: 18
                Layout.bottomMargin: 2
                spacing: 10

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Text {
                        text: window.currentInfo.title
                        color: Theme.text
                        font.pixelSize: Theme.fontTitle
                        font.weight: Font.Bold
                        Accessible.role: Accessible.Heading
                    }
                    Text {
                        text: window.currentInfo.subtitle
                        color: Theme.textSecondary
                        font.pixelSize: Theme.fontSmall
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }

                StatusPill {
                    visible: window.engineOn && window.delayMs > 0
                    icon: ""
                    text: "Delay " + Math.round(window.delayMs) + " ms"
                    tone: window.delayMs < 150 ? Theme.success : window.delayMs < Theme.latencyBudgetMs * 0.85 ? Theme.accent : Theme.warning
                    clickable: true
                    onClicked: window.showPage("setup/performance")
                    ToolTipArea {
                        anchors.fill: parent
                        text: "Total delay from your microphone to the call app (includes a 25 ms estimate for the "
                              + "virtual microphone). Click for the breakdown."
                    }
                }
                StatusPill {
                    text: !window.engineOn ? "Off"
                          : window.muted ? "Muted"
                          : window.engState === "Running" ? "Live"
                          : window.engState
                    tone: !window.engineOn ? Theme.textSecondary
                          : window.muted ? Theme.danger
                          : Theme.stateColor(window.engState)
                    pulse: window.engineOn && !window.muted && window.engState === "Running"
                    clickable: window.engineOn && window.engState !== "Running"
                    onClicked: window.showPage("setup/diagnostics")
                }
            }

            // Actionable engine / routing warnings
            Rectangle {
                visible: warningText.text !== ""
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pageMargin
                Layout.rightMargin: Theme.pageMargin
                Layout.topMargin: 10
                implicitHeight: warningRow.implicitHeight + 18
                radius: Theme.radiusSmall
                color: Theme.warningMuted
                border.color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.4)
                RowLayout {
                    id: warningRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 12
                    spacing: 10
                    Text {
                        text: ""
                        font.family: Theme.iconFont
                        font.pixelSize: 13
                        color: Theme.warning
                        Layout.alignment: Qt.AlignTop
                    }
                    Text {
                        id: warningText
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: Theme.text
                        font.pixelSize: Theme.fontSmall
                        text: {
                            if (backend.engineState === "Error" || backend.engineState === "Recovering")
                                return backend.engineMessage
                            // Home and Setup explain routing problems themselves.
                            if (window.currentKey === "home" || window.currentKey === "setup")
                                return ""
                            if (backend.engineState === "Running (no output)")
                                return backend.engineMessage
                            return backend.routingWarning
                        }
                    }
                    LinkText {
                        visible: window.currentKey !== "setup"
                        text: "Open Setup"
                        onClicked: window.showPage("setup/devices")
                    }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 4
                currentIndex: window.currentInfo.index

                HomeScreen { onOpenPage: (key) => window.showPage(key) }                     // 0
                VoiceScreen { id: voiceScreen; onOpenPage: (key) => window.showPage(key) }  // 1
                SetupScreen { id: setupScreen; onOpenPage: (key) => window.showPage(key) }  // 2
                HelpScreen {}                                                               // 3
            }
        }
    }

    UpdateDialogs {}
}
