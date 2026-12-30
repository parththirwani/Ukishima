pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"
import "../components"

PillSurface {
    id: panel
    mTop: 15; mLeft: 19; mRight: 19; mBottom: 15
    implicitHeight: body.implicitHeight
    property bool shortcutsOpen: false
    property int editing: -1
    property var modifiers: []
    property string letter: ""
    readonly property var names: ["Start call", "Mute", "Resume", "Hang up"]
    readonly property var mods: ["SUPER","CTRL","ALT","SHIFT"]
    readonly property string primary: Voice.needsSetup && !Voice.busy ? "Set up Voice" : Voice.connecting ? "Cancel" : Voice.paused ? "Resume" : Voice.live ? "Mute" : "Start call"
    onOpenChanged: {
        editing = -1
        shortcutsOpen = false
        if (open) Voice.configure([])
    }
    function record(index) {
        if (editing === index) { editing = -1; return }
        const parts = Voice.shortcuts[index].split(" + ")
        letter = parts.pop()
        modifiers = parts
        editing = index
        panel.forceActiveFocus()
    }
    function save() {
        if (!modifiers.length || !letter) return
        Voice.configure([String(editing),modifiers.concat([letter]).join(" + ")])
        editing = -1
    }
    Keys.onPressed: e => {
        if (editing < 0) return
        e.accepted = true
        if (e.key === Qt.Key_Escape) { editing = -1; return }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { save(); return }
        const k = e.key
        if ((k>=Qt.Key_A && k<=Qt.Key_Z) || (k>=Qt.Key_0 && k<=Qt.Key_9))
            letter = String.fromCharCode(k)
        else if (k>=Qt.Key_F1 && k<=Qt.Key_F12)
            letter = "F"+(k-Qt.Key_F1+1)
        else return
        const held = [Qt.MetaModifier,Qt.ControlModifier,Qt.AltModifier,Qt.ShiftModifier]
        const selected = mods.filter((m,i) => e.modifiers & held[i])
        if (selected.length) modifiers = selected
    }

    component Label: Text {
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 13*panel.s
        font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    component Action: Rectangle {
        id: action
        property string label: ""
        property string icon: ""
        property color ink: Theme.cream
        property color base: Theme.frameBg
        signal clicked()
        color: area.containsMouse && enabled ? Qt.tint(base,Qt.alpha(ink,.12)) : base
        radius: height/2
        height: 36*panel.s
        opacity: enabled ? 1 : .45
        scale: area.pressed ? .96 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Row {
            anchors.centerIn: parent
            spacing: 7*panel.s
            GlyphIcon {
                visible: !!action.icon
                name: action.icon
                width: 15*panel.s; height: width
                color: action.ink
                rotation: action.icon==="phone" ? 135 : 0
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                text: action.label
                color: action.ink
                font.pixelSize: 12*panel.s
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: action.clicked() }
    }
    Column {
        id: body
        width: parent.width
        spacing: 12*panel.s
        Item {
            width: parent.width; height: 24*panel.s
            GlyphIcon { name: "waves"; color: Theme.accent; width: 19*panel.s; height: width; anchors.verticalCenter: parent.verticalCenter }
            Label {
                x: 27*panel.s; height: parent.height; text: "ChatGPT Voice"
                font.pixelSize: 15*panel.s; font.weight: Font.DemiBold
            }
            Label {
                anchors.right: close.left; anchors.rightMargin: 12*panel.s
                height: parent.height; text: "projects"; color: Theme.iconDim; font.pixelSize: 12*panel.s
            }
            IconChip { id: close; s: panel.s; glyph: "close"; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; onClicked: panel.requestClose() }
        }
        Rectangle {
            width: parent.width; height: 74*panel.s; radius: 17*panel.s
            color: Qt.alpha(Voice.busy ? Voice.tint : Theme.cream, .06)
            border.width: 1; border.color: Voice.busy ? Qt.alpha(Voice.tint,.16) : Theme.hairSoft
            VoiceWave {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 11*panel.s; height: 26*panel.s; width: parent.width-36*panel.s
                bars: 45; s: panel.s; tint: Voice.busy ? Voice.tint : Theme.iconDim
            }
            Label {
                y: 41*panel.s; height: 23*panel.s
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width-22*panel.s; horizontalAlignment: Text.AlignHCenter
                color: Voice.busy ? Voice.tint : Theme.subtle
                text: Voice.busy ? Voice.title + "   ·   " + Voice.clock + (Voice.paused ? " left" : "")
                    : Voice.error || (Voice.needsSetup ? "Connect ChatGPT desktop" : Voice.phase==="warm" ? "Ready" : Voice.title)
                font.pixelSize: 12*panel.s; font.features: ({ "tnum": 1 })
            }
        }
        Row {
            width: parent.width; spacing: 8*panel.s
            Action {
                width: hang.visible ? (parent.width-parent.spacing)/2 : parent.width
                label: panel.primary
                icon: Voice.connecting ? "close" : Voice.live ? "mic-off" : "mic"
                base: Voice.busy ? Qt.alpha(Voice.tint,.16) : Theme.accent
                ink: Voice.busy ? Voice.tint : (base.hslLightness>.53 ? "#181818" : "#ffffff")
                onClicked: { if (Voice.needsSetup) panel.requestClose(); Voice.command(Voice.connecting) }
            }
            Action {
                id: hang; visible: Voice.live || Voice.paused
                width: (parent.width-parent.spacing)/2; label: "Hang up"; icon: "phone"
                ink: Theme.light ? "#b32b37" : "#ff858b"; base: Qt.alpha(ink,.13)
                onClicked: Voice.command(true)
            }
        }
        Rectangle { width: parent.width; height: 1; color: Theme.hair }
        Item {
            width: parent.width; height: 21*panel.s
            GlyphIcon { width: 16*panel.s; height: width; name: "keyboard"; color: Theme.iconDim; anchors.verticalCenter: parent.verticalCenter }
            Label { x: 24*panel.s; height: parent.height; text: "Keyboard shortcuts"; color: reveal.containsMouse ? Theme.accent : Theme.cream }
            GlyphIcon {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                width: 15*panel.s; height: width; name: "chevron-down"; color: Theme.iconDim
                rotation: panel.shortcutsOpen ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Motion.fast } }
            }
            MouseArea {
                id: reveal; anchors.fill: parent; anchors.margins: -5*panel.s; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { panel.editing=-1; panel.shortcutsOpen=!panel.shortcutsOpen }
            }
        }
        Column {
            visible: panel.shortcutsOpen
            width: parent.width; spacing: 5*panel.s
            Repeater {
                model: panel.names
                Rectangle {
                    id: shortcut
                    required property string modelData
                    required property int index
                    width: parent.width; height: 32*panel.s; radius: 8*panel.s
                    color: panel.editing===index ? Qt.alpha(Theme.accent,.12) : rowArea.containsMouse ? Theme.frameBg : "transparent"
                    Label { x: 5*panel.s; text: shortcut.modelData; height: parent.height; font.pixelSize: 12*panel.s }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 4*panel.s
                        anchors.verticalCenter: parent.verticalCenter; spacing: 4*panel.s
                        Repeater {
                            model: panel.editing===shortcut.index ? panel.modifiers.concat([panel.letter]) : (Voice.shortcuts[shortcut.index] || "").split(" + ")
                            Rectangle {
                                required property string modelData
                                width: cap.implicitWidth+13*panel.s; height: 23*panel.s; radius: 6*panel.s
                                color: Theme.frameBg; border.color: Theme.hair
                                Label {
                                    id: cap; anchors.centerIn: parent
                                    text: parent.modelData[0]+parent.modelData.slice(1).toLowerCase()
                                    font.pixelSize: 11*panel.s
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: rowArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                        enabled: Voice.installed && Voice.shortcuts.length===4 && !Voice.saving
                        onClicked: panel.record(shortcut.index)
                    }
                }
            }
            Row {
                visible: panel.editing>=0
                spacing: 5*panel.s
                Repeater {
                    model: panel.mods
                    Action {
                        required property string modelData
                        readonly property bool chosen: panel.modifiers.includes(modelData)
                        width: 55*panel.s; height: 28*panel.s; label: modelData[0]+modelData.slice(1).toLowerCase()
                        ink: chosen ? Theme.accent : Theme.iconDim
                        base: chosen ? Qt.alpha(Theme.accent,.13) : Theme.frameBg
                        onClicked: {
                            panel.modifiers=panel.mods.filter(m=>m===modelData ? !chosen : panel.modifiers.includes(m))
                            panel.forceActiveFocus()
                        }
                    }
                }
                Action {
                    label: "Save"; width: 72*panel.s; height: 28*panel.s
                    enabled: panel.modifiers.length>0; ink: Theme.cream; base: Qt.alpha(Theme.accent,.24)
                    onClicked: panel.save()
                }
            }
            Item {
                width: parent.width; height: 32*panel.s
                Label {
                    width: parent.width-60*panel.s; height: parent.height
                    color: Theme.subtle; font.pixelSize: 11*panel.s; wrapMode: Text.Wrap
                    text: panel.editing>=0 ? "Choose modifiers, then type a letter, number or F-key." : Voice.feedback || "Select a shortcut to edit it."
                }
                Action {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 57*panel.s; height: 26*panel.s
                    enabled: Voice.installed
                    label: panel.editing>=0 ? "Cancel" : "Reset"
                    onClicked: { if (panel.editing>=0) panel.editing=-1; else Voice.configure(["reset"]) }
                }
            }
        }
    }
}
