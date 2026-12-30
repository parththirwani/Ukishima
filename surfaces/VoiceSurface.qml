pragma ComponentBehavior: Bound
import QtQuick
import "../Singletons"
import "../components"

PillSurface {
    id: panel
    mTop: 15; mLeft: 19; mRight: 19; mBottom: 15
    implicitHeight: body.implicitHeight
    property bool shortcutsOpen: false
    property bool modelsOpen: false
    property bool picking: false
    function selectProject(name) {
        if (Voice.selecting) return
        Voice.project(["select",name])
        picking = false
    }
    Connections {
        target: Voice
        function onBusyChanged() { if (Voice.busy) { panel.picking=false; panel.modelsOpen=false } }
        function onTrustPathChanged() { if (Voice.trustPath) panel.picking=false }
    }
    property int editing: -1
    property var modifiers: []
    property string letter: ""
    readonly property var names: ["Start call", "Mute", "Resume", "Hang up"]
    readonly property var mods: ["SUPER","CTRL","ALT","SHIFT"]
    readonly property string primary: Voice.needsSetup && !Voice.busy ? "Set up Voice" : Voice.connecting ? "Cancel" : Voice.paused ? "Resume" : Voice.live ? "Mute" : "Start call"
    onOpenChanged: {
        editing = -1
        picking = false
        modelsOpen = false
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
            IconChip { id: close; s: panel.s; glyph: "close"; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; onClicked: panel.requestClose() }
        }
        Rectangle {
            id: destination
            width: parent.width; height: 46*panel.s; radius: 12*panel.s
            color: Qt.alpha(Theme.cream, choose.containsMouse ? .10 : .045)
            border.color: panel.picking ? Qt.alpha(Theme.accent,.5) : Theme.hairSoft
            Column {
                x: 12*panel.s; width: parent.width-46*panel.s
                anchors.verticalCenter: parent.verticalCenter; spacing: 2*panel.s
                Label {
                    width: parent.width; text: Voice.busy ? "Current project" : "Project for new chats"
                    font.pixelSize: 10*panel.s; color: Theme.subtle
                }
                Label {
                    width: parent.width; textFormat: Text.PlainText
                    text: Voice.selecting && !Voice.modelPending && !Voice.powerPending ? "Updating…" : Voice.destination.valid ? Voice.destination.selected || "No project" : "Choose a project"
                    font.weight: Font.DemiBold
                }
            }
            GlyphIcon {
                anchors.right: parent.right; anchors.rightMargin: 12*panel.s; anchors.verticalCenter: parent.verticalCenter
                width: 15*panel.s; height: width; name: "chevron-down"; color: Theme.iconDim
                visible: !Voice.busy
                rotation: panel.picking ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Motion.fast } }
            }
            MouseArea {
                id: choose; anchors.fill: parent; hoverEnabled: true
                enabled: Voice.phase==="warm" && !Voice.destination.pending && !Voice.selecting
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    panel.modelsOpen = false
                    panel.picking = !panel.picking
                    panel.editing = -1
                    panel.shortcutsOpen = false
                    if (panel.picking) {
                        filter.clear()
                        filter.forceActiveFocus()
                        Voice.project(["refresh"])
                    }
                }
            }
        }
        Column {
            visible: panel.picking && !Voice.destination.pending
            width: parent.width; spacing: 7*panel.s
            Rectangle {
                width: parent.width; height: 31*panel.s; radius: 9*panel.s
                color: Theme.frameBg
                border.color: filter.activeFocus ? Qt.alpha(Theme.accent,.45) : Theme.hair
                TextInput {
                    id: filter
                    anchors.fill: parent; anchors.leftMargin: 10*panel.s; anchors.rightMargin: 10*panel.s
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.font; font.pixelSize: 12*panel.s; color: Theme.cream
                    clip: true
                    Keys.onEscapePressed: panel.picking = false
                    Keys.onReturnPressed: if (choices.count===1 && !choices.model[0].duplicate) panel.selectProject(choices.model[0].name)
                    Label {
                        anchors.fill: parent; text: "Search projects or folders"; visible: !filter.text
                        color: Theme.dim; font.pixelSize: 12*panel.s
                    }
                }
            }
            ListView {
                id: choices
                width: parent.width; height: Math.min(5,Math.max(1,count))*41*panel.s
                clip: true; boundsBehavior: Flickable.StopAtBounds
                model: (Voice.destination.items || []).filter(p => (p.name || "No project").concat(" ",p.paths.join(" ")).toLowerCase().includes(filter.text.trim().toLowerCase()))
                onModelChanged: positionViewAtBeginning()
                Label { visible: choices.count===0; anchors.centerIn: parent; text: "No matching projects"; color: Theme.subtle }
                delegate: Rectangle {
                    id: option
                    required property var modelData
                    width: choices.width; height: 41*panel.s; radius: 9*panel.s
                    readonly property bool chosen: Voice.destination.valid && modelData.name===Voice.destination.selected
                    color: chosen ? Qt.alpha(Theme.accent,.12) : optionArea.containsMouse ? Theme.frameBg : "transparent"
                    Column {
                        x: 10*panel.s; width: parent.width-43*panel.s; spacing: 2*panel.s
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width; text: option.modelData.name || "No project"
                            textFormat: Text.PlainText; color: option.chosen ? Theme.accent : Theme.cream
                        }
                        Label {
                            width: parent.width; color: Theme.subtle; font.pixelSize: 10*panel.s
                            textFormat: Text.PlainText; elide: Text.ElideMiddle
                            text: option.modelData.duplicate ? "Rename duplicate projects in ChatGPT" : !option.modelData.name ? "Start outside a project" : option.modelData.paths.length ? option.modelData.paths.join("  ·  ").replace(Voice.home+"/","~/") : "ChatGPT project"
                        }
                    }
                    GlyphIcon {
                        visible: option.chosen; anchors.right: parent.right; anchors.rightMargin: 11*panel.s
                        anchors.verticalCenter: parent.verticalCenter; width: 15*panel.s; height: width
                        name: "check"; color: Theme.accent
                    }
                    MouseArea {
                        id: optionArea; anchors.fill: parent; hoverEnabled: true; enabled: !Voice.selecting && !option.modelData.duplicate
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.selectProject(option.modelData.name)
                    }
                }
                Rectangle {
                    visible: choices.count>5; parent: choices
                    width: 3*panel.s; radius: width/2; x: choices.width-width
                    height: choices.height*choices.visibleArea.heightRatio
                    y: choices.height*choices.visibleArea.yPosition
                    color: Theme.hair
                }
            }
            Action {
                enabled: !Voice.selecting
                width: parent.width; label: "Choose a new folder…"; icon: "plus"; ink: Theme.accent
                onClicked: { panel.requestClose(); Voice.project(["browse"]) }
            }
        }
        Rectangle {
            visible: !panel.picking && !Voice.destination.pending && Voice.installed
            width: parent.width; height: 40*panel.s; radius: 12*panel.s
            color: Qt.alpha(Theme.cream, modelToggle.containsMouse ? .10 : .045)
            border.color: panel.modelsOpen ? Qt.alpha(Theme.accent,.5) : Theme.hairSoft
            Label {
                x: 12*panel.s; height: parent.height; text: "GPT model"
                color: Theme.subtle; font.pixelSize: 12*panel.s
            }
            Label {
                x: 93*panel.s; width: parent.width-x-(Voice.busy ? 12 : 36)*panel.s
                height: parent.height; horizontalAlignment: Text.AlignRight
                text: Voice.modelPending ? "Updating…" : Voice.destination.model || (Voice.busy ? "ChatGPT" : "Choose model")
                textFormat: Text.PlainText; font.weight: Font.DemiBold
                color: panel.modelsOpen ? Theme.accent : Theme.cream
            }
            GlyphIcon {
                visible: !Voice.busy
                anchors.right: parent.right; anchors.rightMargin: 12*panel.s; anchors.verticalCenter: parent.verticalCenter
                width: 15*panel.s; height: width; name: "chevron-down"; color: Theme.iconDim
                rotation: panel.modelsOpen ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Motion.fast } }
            }
            MouseArea {
                id: modelToggle
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                enabled: Voice.phase==="warm" && !Voice.selecting
                onClicked: {
                    panel.modelsOpen = !panel.modelsOpen
                    panel.shortcutsOpen = false
                    panel.editing = -1
                    if (panel.modelsOpen) Voice.project(["model"])
                }
            }
        }
        ListView {
            id: modelChoices
            visible: panel.modelsOpen && count>0
            width: parent.width; height: Math.min(5,count)*36*panel.s
            clip: true; boundsBehavior: Flickable.StopAtBounds
            model: Voice.destination.models || []
            onModelChanged: {
                const selected = model.findIndex(m => m.name === Voice.destination.model)
                if (selected>=0) positionViewAtIndex(selected,ListView.Contain)
            }
            delegate: Rectangle {
                id: modelOption
                required property var modelData
                readonly property bool chosen: modelData.name===Voice.destination.model
                width: modelChoices.width; height: 36*panel.s; radius: 9*panel.s
                color: chosen ? Qt.alpha(Theme.accent,.12) : modelArea.containsMouse ? Theme.frameBg : "transparent"
                opacity: modelData.enabled ? 1 : .45
                Label {
                    x: 12*panel.s; width: parent.width-50*panel.s; height: parent.height
                    text: modelOption.modelData.name + (modelOption.modelData.enabled ? "" : "  ·  Unavailable")
                    textFormat: Text.PlainText; color: modelOption.chosen ? Theme.accent : Theme.cream
                }
                GlyphIcon {
                    visible: modelOption.chosen; name: "check"; color: Theme.accent
                    anchors.right: parent.right; anchors.rightMargin: 12*panel.s; anchors.verticalCenter: parent.verticalCenter
                    width: 15*panel.s; height: width
                }
                MouseArea {
                    id: modelArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    enabled: modelOption.modelData.enabled && !Voice.selecting && Voice.phase==="warm"
                    onClicked: {
                        panel.modelsOpen = false
                        if (!modelOption.chosen) Voice.project(["model",modelOption.modelData.name])
                    }
                }
            }
            Rectangle {
                visible: modelChoices.count>5
                width: 3*panel.s; radius: width/2; x: modelChoices.width-width
                height: modelChoices.height*modelChoices.visibleArea.heightRatio
                y: modelChoices.height*modelChoices.visibleArea.yPosition
                color: Theme.hair
            }
        }
        Column {
            visible: !panel.picking && !panel.modelsOpen && !Voice.destination.pending && !!Voice.destination.power
            width: parent.width; spacing: 6*panel.s
            Label {
                width: parent.width; color: Theme.subtle; font.pixelSize: 11*panel.s
                text: Voice.powerPending ? "Setting power to " + Voice.requestedPower + "…" : "Power"
            }
            Rectangle {
                width: parent.width; height: 34*panel.s; radius: 11*panel.s
                color: Qt.alpha(Theme.cream,.045); border.color: Theme.hairSoft
                Row {
                    anchors.fill: parent; anchors.margins: 3*panel.s
                    Repeater {
                        id: powerLevels
                        model: Voice.destination.levels || []
                        delegate: Rectangle {
                            id: level
                            required property string modelData
                            readonly property bool selected: modelData === Voice.destination.power
                            width: parent.width / Math.max(1,powerLevels.count); height: parent.height
                            radius: 8*panel.s
                            color: selected ? Qt.alpha(Theme.accent,.18) : levelArea.containsMouse ? Qt.alpha(Theme.cream,.09) : "transparent"
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Label {
                                anchors.centerIn: parent
                                text: level.modelData; font.pixelSize: 11*panel.s
                                font.weight: level.selected ? Font.DemiBold : Font.Medium
                                color: level.selected ? Theme.accent : Theme.cream
                                opacity: level.selected || levelArea.enabled ? 1 : .5
                            }
                            MouseArea {
                                id: levelArea; anchors.fill: parent; hoverEnabled: true
                                enabled: Voice.phase==="warm" && !Voice.selecting && !level.selected
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Voice.project(["power",level.modelData])
                            }
                        }
                    }
                }
            }
        }
        Column {
            visible: !!Voice.destination.message && !Voice.busy
            width: parent.width; spacing: 8*panel.s
            Label {
                visible: !!Voice.trustPath; text: "Trust this folder?"; font.weight: Font.DemiBold
            }
            Label {
                visible: !!Voice.trustPath; width: parent.width; textFormat: Text.PlainText
                text: Voice.trustPath; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone; color: Theme.accent
            }
            Label {
                width: parent.width; font.pixelSize: 12*panel.s; color: Theme.subtle
                text: Voice.destination.message || ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideNone
            }
            Row {
                visible: !!Voice.destination.pending; spacing: 8*panel.s
                Action { width: 150*panel.s; label: "Cancel"; onClicked: Voice.project(["cancel"]) }
                Action {
                    visible: !!Voice.trustPath; width: 160*panel.s; label: "Trust folder"; ink: Theme.accent
                    onClicked: Voice.project(["trust",Voice.trustPath])
                }
            }
        }
        Rectangle {
            visible: !panel.picking && !panel.modelsOpen && !Voice.destination.pending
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
            visible: !panel.picking && !panel.modelsOpen && !Voice.destination.pending
            width: parent.width; spacing: 8*panel.s
            Action {
                width: hang.visible ? (parent.width-parent.spacing)/2 : parent.width
                enabled: Voice.needsSetup || Voice.busy || Voice.phase==="offline" || Voice.phase==="error" || (!Voice.selecting && Voice.phase==="warm" && Voice.destination.valid===true)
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
                onClicked: { panel.editing=-1; panel.picking=false; panel.modelsOpen=false; panel.shortcutsOpen=!panel.shortcutsOpen }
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
