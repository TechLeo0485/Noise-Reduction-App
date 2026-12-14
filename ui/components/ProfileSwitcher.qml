import QtQuick
import VoiceStudio

// Applies a performance profile. Profiles meant to run without voice isolation (Minimal, Low Resource) never switch
// it off silently: while isolation is on, the user chooses first whether to switch it off or keep it.
Item {
    id: root

    property string pendingKey

    function choose(key) {
        let profile = null
        for (const p of backend.performanceModes)
            if (p.key === key) profile = p
        if (profile === null)
            return
        if (profile.disablesIsolation && backend.params.isolationEnabled === true) {
            pendingKey = key
            confirm.title = "Switch off voice isolation too?"
            confirm.text = "<b>" + profile.label + "</b> is meant to run without voice isolation, the most demanding "
                           + "stage. If you switch it off, other people's voices can be heard in your calls again.<br><br>"
                           + "Keep it on to use " + profile.label + " for everything else."
            confirm.open()
            return
        }
        backend.setPerformanceMode(key, false)
    }

    ConfirmDialog {
        id: confirm
        confirmText: "Switch isolation off"
        altText: "Keep isolation on"
        danger: true
        onAccepted: backend.setPerformanceMode(root.pendingKey, true)
        onAlternate: backend.setPerformanceMode(root.pendingKey, false)
        // Cancel / Esc: nothing changes.
    }
}
