import QtQuick
import QtQuick.Layouts
import VoiceStudio

// Setup > Updates: the GitHub release check (Updater). Nothing is downloaded or installed without asking.
ScreenPage {
    id: page

    Card {
        title: "Updates"
        subtitle: "You have VoiceStudio " + updater.currentVersion
        icon: ""
        VsSwitch {
            label: "Check for updates when VoiceStudio starts"
            description: "Asks before anything is downloaded. Your settings and recorded voice are kept."
            checked: updater.checkAtStart
            onToggled: (value) => updater.checkAtStart = value
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            VsButton {
                text: updater.state === "available" ? "Update to " + updater.latestVersion : "Check now"
                primary: updater.state === "available"
                enabled: updater.state !== "checking" && updater.state !== "downloading" && updater.state !== "installing"
                onClicked: updater.state === "available" ? updater.showPrompt() : updater.checkNow()
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSmall
                color: updater.state === "error" ? Theme.warning : Theme.textSecondary
                text: updater.state === "checking" ? "Checking..."
                      : updater.state === "upToDate" ? "You have the newest version."
                      : updater.state === "available" ? "Version " + updater.latestVersion + " is ready to install."
                      : updater.state === "downloading" ? "Downloading " + Math.round(updater.progress * 100) + " %"
                      : updater.state === "installing" ? "Installing..."
                      : updater.state === "error" ? updater.error
                      : ""
            }
        }
    }

    Card {
        visible: updater.notes !== ""
        title: "What's new in " + updater.latestVersion
        icon: ""
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            textFormat: Text.MarkdownText
            color: Theme.textSecondary
            font.pixelSize: Theme.fontSmall
            text: updater.notes
            onLinkActivated: (link) => Qt.openUrlExternally(link)
        }
        LinkText {
            visible: updater.releaseUrl !== ""
            text: "Open the release page"
            onClicked: Qt.openUrlExternally(updater.releaseUrl)
        }
    }
}
