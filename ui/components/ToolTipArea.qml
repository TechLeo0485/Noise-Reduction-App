import QtQuick
import QtQuick.Controls.Basic
import VoiceStudio

// A short explanation shown when the pointer rests over the parent area. Passive (HoverHandler): it never takes
// clicks away from the control underneath. Put it inside the control with anchors.fill: parent.
// The handler belongs to the parent item: on this item, which lies on top of the control's MouseArea, it kept hover
// events from that MouseArea. The control never lit up under the pointer, and stayed lit after a click.
Item {
    id: root

    property string text

    HoverHandler { id: hover; parent: root.parent }

    ToolTip {
        id: tip
        visible: hover.hovered && root.text !== ""
        delay: 600
        timeout: 8000
        text: root.text
        contentItem: Text {
            text: tip.text
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
        }
        background: Rectangle {
            color: Theme.surfaceRaised
            radius: Theme.radiusSmall
            border.color: Theme.borderStrong
        }
        width: Math.min(implicitWidth, 320)
    }
}
