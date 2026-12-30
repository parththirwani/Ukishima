pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"

Item {
    id: wave
    property int bars: 15
    property real s: 1
    property real phase: 0
    property color tint: Voice.tint
    NumberAnimation on phase {
        running: Voice.connecting && wave.visible
        loops: Animation.Infinite
        from: 0; to: 2*Math.PI; duration: 1100
    }
    Repeater {
        model: wave.bars
        Rectangle {
            required property int index
            readonly property real pos: index/(wave.bars-1)
            readonly property real history: Voice.history[wave.bars-index-1] || 0
            readonly property real sample: Voice.connecting ? 0.4 + 0.32*Math.cos(wave.phase - pos*6.28)
                : Voice.live && !Voice.muted ? history : 0
            anchors.verticalCenter: parent.verticalCenter
            x: (wave.width-width)*pos
            width: Math.max(2*wave.s, wave.width/wave.bars*0.56)
            height: Math.max(width, wave.height*sample)
            radius: width/2
            color: wave.tint
            opacity: (Voice.paused ? 0.45 : 1) * (0.38+0.62*Math.sin(Math.PI*pos))
            Behavior on height { NumberAnimation { duration: 65; easing.type: Easing.OutQuad } }
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
    }
}
