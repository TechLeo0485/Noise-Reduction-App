import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceStudio

// Setup > Devices: the microphone VoiceStudio listens to, the virtual microphone it sends your voice to and the
// headphones used for listening live and voice checks.
ScreenPage {
    id: page

    signal openPage(string key)

    property bool showVirtualMics: false
    property bool changeOutput: false

    readonly property var su: backend.setup

    function defaultName(list) {
        for (let i = 0; i < list.length; ++i)
            if (list[i].isDefault) return list[i].name
        return ""
    }
    function defaultIsVirtual(list) {
        for (let i = 0; i < list.length; ++i)
            if (list[i].isDefault) return list[i].isVirtualCable
        return false
    }
    function countVirtual(list) {
        let n = 0
        for (let i = 0; i < list.length; ++i)
            if (list[i].isVirtualCable) ++n
        return n
    }

    CardGrid {
        wide: page.wide

        Card {
            Layout.fillHeight: true
            title: "1. Your microphone"
            subtitle: "Click the microphone you speak into. The bar under it should move when you talk."
            actions: VsButton { text: "Refresh"; iconText: "\uE72C"; implicitHeight: 32; onClicked: backend.refreshDevices() }
            icon: "\uE720"

            DeviceTile {
                title: "Windows default microphone"
                // Common trap: after making the virtual microphone the Windows default for call apps,
                // VoiceStudio would listen to its own output.
                subtitle: page.defaultIsVirtual(backend.inputDevices)
                          ? "Your Windows default is \"" + page.defaultName(backend.inputDevices)
                            + "\", a virtual device - so VoiceStudio listens to \"" + page.su.micName
                            + "\" instead. Better: pick your real microphone below."
                          : page.defaultName(backend.inputDevices) !== ""
                            ? "Currently: " + page.defaultName(backend.inputDevices)
                              + ". Follows Windows when you change it there."
                            : "Follows the default microphone set in Windows."
                warn: page.defaultIsVirtual(backend.inputDevices)
                selected: backend.inputFollowDefault
                showLevel: selected && backend.engineRunning
                levelDb: backend.inputLevelDb
                onClicked: backend.selectInputDevice("")
            }

            Repeater {
                model: backend.inputDevices
                DeviceTile {
                    required property var modelData
                    visible: !modelData.isVirtualCable || page.showVirtualMics
                    title: modelData.name
                    subtitle: modelData.isVirtualCable ? "Virtual device - not a real microphone; nothing you say reaches it."
                              : !modelData.formatSupported ? "This device reports an unsupported format." : ""
                    warn: modelData.isVirtualCable
                    tag: modelData.isVirtualCable ? "virtual" : (modelData.isDefault ? "Windows default" : "")
                    selected: !backend.inputFollowDefault && backend.inputDeviceId === modelData.id
                    showLevel: selected && backend.engineRunning
                    levelDb: backend.inputLevelDb
                    onClicked: backend.selectInputDevice(modelData.id)
                }
            }

            LinkText {
                visible: page.countVirtual(backend.inputDevices) > 0
                text: page.showVirtualMics ? "Hide virtual devices"
                                           : "Show virtual devices (" + page.countVirtual(backend.inputDevices) + ")"
                onClicked: page.showVirtualMics = !page.showVirtualMics
            }
            Text {
                visible: backend.inputDevices.length === 0
                text: "No microphone found. Plug one in, then press Refresh devices."
                color: Theme.warning
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        Card {
            Layout.fillHeight: true
            title: "2. Send your voice to apps"
            subtitle: "VoiceStudio plays your voice into a virtual microphone. Call apps pick it up from there."
            icon: "\uE8F1"

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statusColumn.implicitHeight + 24
                radius: Theme.radiusSmall
                color: page.su.outputOk ? Theme.successMuted : Theme.warningMuted
                border.color: page.su.outputOk ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.4)
                                               : Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.4)
                ColumnLayout {
                    id: statusColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 12
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: page.su.outputOk ? "✓  Sending your voice to \"" + page.su.outputName + "\""
                              : !page.su.cableInstalled ? "No virtual microphone found"
                              : page.su.outputName !== "" ? "Your voice is going to \"" + page.su.outputName + "\" (a speaker)"
                              : "Your voice is not being sent anywhere yet"
                        color: page.su.outputOk ? Theme.success : Theme.warning
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.StyledText
                        text: page.su.outputOk
                              ? "In Zoom, Teams, Discord or Meet, choose <b>" + page.su.appMicName + "</b> as the microphone."
                              : !page.su.cableInstalled
                                ? "Install VB-CABLE (free) and restart Windows, or mark your own virtual microphone below."
                                : "Other apps cannot hear you. Click <b>Use virtual microphone</b>."
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // VoiceStudio's own driver installed but not running: say why and what to do.
            Rectangle {
                readonly property string vm: page.su.virtualMic !== undefined ? page.su.virtualMic : "notInstalled"
                visible: vm !== "notInstalled" && vm !== "running"
                Layout.fillWidth: true
                implicitHeight: vmText.implicitHeight + 24
                radius: Theme.radiusSmall
                color: Theme.warningMuted
                border.color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.4)
                Text {
                    id: vmText
                    anchors.fill: parent
                    anchors.margins: 12
                    wrapMode: Text.WordWrap
                    textFormat: Text.StyledText
                    color: Theme.text
                    font.pixelSize: 12
                    text: {
                        const st = parent.vm
                        const head = "<b>VoiceStudio Virtual Microphone is installed, but not working yet.</b><br>"
                        if (st === "notStarted")
                            return head + "Restart Windows to finish installing it."
                        if (st === "problem")
                            return head + "Windows reports problem code " + page.su.virtualMicProblem
                                   + ". Restart Windows; if it stays, run VoiceStudio setup again."
                        // blocked: the test-signed driver is not allowed to load
                        if (page.su.secureBoot === true)
                            return head + "It is a free test-signed driver, which Windows only runs in <b>Test Mode</b> - "
                                   + "and Test Mode needs <b>Secure Boot turned off</b>, which is on on this PC. Turn Secure "
                                   + "Boot off in your PC's UEFI/BIOS settings, then run VoiceStudio setup again and allow "
                                   + "Test Mode. Until then, use VB-CABLE."
                        if (page.su.testMode !== true)
                            return head + "It is a free test-signed driver, which Windows only runs in <b>Test Mode</b>, and "
                                   + "Test Mode is off. Run VoiceStudio setup again and allow Test Mode, then restart."
                        return head + "Test Mode is on, but Windows does not trust the driver's certificate. Run "
                               + "VoiceStudio setup again (it installs the certificate), then restart."
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 10
                VsButton {
                    visible: !page.su.outputOk && page.su.canFixOutput
                    primary: true
                    text: "Use virtual microphone"
                    onClicked: backend.fixOutput()
                }
                VsButton {
                    visible: !page.su.cableInstalled
                    primary: true
                    text: "Get VB-CABLE"
                    onClicked: Qt.openUrlExternally("https://vb-audio.com/Cable/")
                }
                VsButton {
                    text: page.changeOutput ? "Done" : "Choose another device"
                    onClicked: page.changeOutput = !page.changeOutput
                }
                VsButton {
                    text: backend.cableTest.running ? "Testing..." : "Test virtual microphone"
                    enabled: !backend.cableTest.running && page.su.cableInstalled
                    onClicked: backend.runVirtualCableTest()
                }
            }

            VsComboBox {
                visible: page.changeOutput
                Layout.fillWidth: true
                model: backend.outputDevices
                textRole: "label"
                currentId: backend.outputDeviceId
                placeholder: "Select where your voice goes (normally a virtual microphone)"
                onPicked: (id) => backend.selectOutputDevice(id)
            }
            Text {
                visible: backend.cableTest.hasResult === true || backend.cableTest.running === true
                text: backend.cableTest.message !== undefined ? backend.cableTest.message : ""
                color: backend.cableTest.running ? Theme.textSecondary : (backend.cableTest.ok ? Theme.success : Theme.warning)
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Expander {
                title: "Use my own virtual microphone"
                hint: "Any virtual audio driver, not only VB-CABLE"
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    text: "Devices with \"cable\" or \"virtual\" in the name are found automatically. If yours is not, "
                          + "switch it on here: its playback side becomes where VoiceStudio sends your voice, and its "
                          + "recording side is hidden from the microphone list."
                }
                Text { text: "Playback side (VoiceStudio sends your voice here)"; color: Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold }
                Repeater {
                    model: backend.outputDevices
                    VsSwitch {
                        required property var modelData
                        label: modelData.name
                        description: modelData.isVirtualCable && !modelData.userVirtual ? "Detected as virtual automatically" : ""
                        enabled: !modelData.isVirtualCable || modelData.userVirtual
                        checked: modelData.isVirtualCable
                        onToggled: (value) => backend.setDeviceVirtual(modelData.id, value)
                    }
                }
                Text { text: "Recording side (call apps use this as the microphone)"; color: Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold }
                Repeater {
                    model: backend.inputDevices
                    VsSwitch {
                        required property var modelData
                        label: modelData.name
                        description: modelData.isVirtualCable && !modelData.userVirtual ? "Detected as virtual automatically" : ""
                        enabled: !modelData.isVirtualCable || modelData.userVirtual
                        checked: modelData.isVirtualCable
                        onToggled: (value) => backend.setDeviceVirtual(modelData.id, value)
                    }
                }
            }
        }

        Card {
            Layout.fillHeight: true
            title: "3. Headphones (optional)"
            subtitle: "Where you hear yourself (Listen live on Home) and voice checks. Use headphones, not speakers."
            icon: "\uE7F6"
            VsComboBox {
                Layout.fillWidth: true
                model: backend.outputDevices
                textRole: "label"
                currentId: backend.monitorDeviceId
                placeholder: "Windows default output"
                onPicked: (id) => backend.selectMonitorDevice(id)
            }
            ParamSlider { paramKey: "monitorGainDb" }
            Text {
                visible: backend.streamInfo.monitorError !== undefined && backend.streamInfo.monitorError !== ""
                text: backend.streamInfo.monitorError !== undefined ? backend.streamInfo.monitorError : ""
                color: Theme.warning
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }
}
