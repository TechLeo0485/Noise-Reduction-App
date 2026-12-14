import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup > General: start-up and tray behaviour, recovery, layout, privacy and "start over".
ScreenPage {
    id: page

    signal openPage(string key)

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "Start-up and window"
            icon: ""
            VsSwitch {
                label: "Keep running when I close the window"
                description: "VoiceStudio stays in the notification area (next to the clock). Right-click its icon to quit."
                enabled: backend.trayAvailable
                checked: backend.closeToTray
                onToggled: (value) => backend.closeToTray = value
            }
            VsSwitch {
                label: "Start with Windows"
                description: "Starts in the notification area when you sign in, so your voice is ready in every call"
                checked: backend.startWithWindows
                onToggled: (value) => backend.startWithWindows = value
            }
            VsSwitch {
                label: "Reconnect automatically"
                description: "Restart audio by itself after unplugging a device, Bluetooth drop-outs or sleep"
                checked: backend.autoRecover
                onToggled: (value) => backend.autoRecover = value
            }
            VsSwitch {
                label: "Compact sidebar"
                description: "Show only icons in the sidebar. It also folds by itself when the window is narrow."
                checked: backend.sidebarCollapsed
                onToggled: (value) => backend.sidebarCollapsed = value
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Theme.spacing

            Card {
                title: "Privacy"
                icon: ""
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    text: "Everything runs on this computer. Nothing is uploaded, there is no account or tracking. Only "
                          + "the voice you record for voice isolation is saved, in its own folder. The only connection "
                          + "VoiceStudio makes is the update check with GitHub (Updates tab), which you can turn off."
                }
            }

            Card {
                title: "Start over"
                subtitle: "Reset every setting"
                icon: ""
                iconColor: Theme.textSecondary
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textSecondary
                    font.pixelSize: Theme.fontSmall
                    text: "Restores every setting, including keyboard shortcuts, to its default. Your saved situations "
                          + "and voices, your recorded voice and the devices you marked as virtual are kept."
                }
                VsButton { text: "Reset all settings"; danger: true; onClicked: confirmReset.open() }
            }
        }
    }

    ConfirmDialog {
        id: confirmReset
        title: "Reset all settings?"
        text: "Every setting goes back to its default. This cannot be undone. Your recorded voice, saved situations "
              + "and voices are kept."
        confirmText: "Reset"
        danger: true
        onAccepted: backend.resetToDefaults()
    }
}
