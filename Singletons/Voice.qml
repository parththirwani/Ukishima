pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    property bool installed: false
    property var destination: ({items:[],valid:false,pending:false})
    readonly property string trustPath: destination.trust || ""
    property bool selecting: false
    property string requestedPower: ""
    readonly property bool powerPending: selecting && requestedPower !== ""
    property bool modelRequest: false
    readonly property bool modelPending: selecting && modelRequest
    function project(args) {
        if (phase!=="warm" || selecting) return
        requestedPower = args[0] === "power" ? args[1] : ""
        modelRequest = args[0] === "model"
        selecting = true
        projectProcess.command = [home+"/.local/bin/ukishima-voice","--project"].concat(args)
        projectProcess.running = true
        projectTimeout.restart()
    }
    Process {
        id: projectProcess
        onExited: code => { if (code !== 0) root.selecting=false }
    }
    Timer { id: projectTimeout; interval: 10000; onTriggered: root.selecting=false }

    FileView {
        id: choicesFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/chatgpt-voice/destinations.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.destination = JSON.parse(text())
            root.selecting = false
            projectTimeout.stop()
        }
    }
    readonly property bool needsSetup: !installed || phase === "setup"
    property var event: ({state:"offline"})
    readonly property string phase: event.state
    readonly property bool live: phase === "listening"
    readonly property bool paused: phase === "standby"
    readonly property bool connecting: phase === "connecting"
    readonly property bool busy: live || connecting || paused
    readonly property bool shown: busy || farewell.running || problem.running
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property bool muted: live && (!mic || !mic.audio || mic.audio.muted)
    readonly property color tint: paused || muted || problem.running ? Theme.accent : (Theme.light ? "#16735b" : "#70dfbb")
    readonly property string title: connecting ? (event.detail || "Connecting") : paused ? "Muted" : muted ? "Mic off" : live ? "Listening" : problem.running ? "Call interrupted" : farewell.running ? "Call ended" : phase === "loading" ? "Preparing" : "ChatGPT Voice"
    property string error: ""
    property double now: Date.now()/1000
    readonly property int seconds: paused ? Math.max(0,Math.ceil(event.at + event.standby - now)) : Math.max(0,Math.floor(now - (event.started || now)))
    readonly property string clock: Math.floor(seconds/60) + ":" + String(seconds%60).padStart(2,"0")
    property var history: []
    property var shortcuts: []
    property string feedback: ""
    property bool saving: false
    function command(end) {
        if (needsSetup && !busy) {
            Quickshell.execDetached(["xdg-terminal-exec","--hold","--",Config.hyprPath("scripts","setup-voice.sh")])
            return
        }
        Quickshell.execDetached([home + "/.local/bin/ukishima-voice"].concat(end ? ["--end"] : []))
    }
    function configure(args) {
        if (settings.running) return
        feedback = ""
        saving = args.length > 0
        settings.command = ["python3",Config.hyprPath("scripts","voice-keys.py")].concat(args)
        settings.running = true
    }
    Component.onCompleted: configure([])
    Process {
        id: settings
        stdout: SplitParser {
            onRead: line => {
                const reply = JSON.parse(line)
                if (reply.keys) root.shortcuts = reply.keys
                if (reply.installed !== undefined) root.installed = reply.installed
                root.feedback = reply.error || (root.saving ? "Shortcuts saved" : "")
                reset.restart()
            }
        }
        onExited: code => {
            root.saving = false
            if (code !== 0 && !root.feedback) root.feedback = "Could not update shortcuts"
        }
    }
    Timer { id: reset; interval: 4000; onTriggered: root.feedback = "" }
    Timer { id: farewell; interval: 1600 }
    Timer { id: problem; interval: 5500 }
    Timer {
        interval: 2000
        running: !root.installed || root.phase === "offline" || root.phase === "setup"
        repeat: true
        onTriggered: {
            file.reload()
            if (!root.installed && root.phase !== "offline" && root.phase !== "setup") root.configure([])
        }
    }
    FileView {
        id: file
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/chatgpt-voice/island.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const next = JSON.parse(file.text())
            root.now = Date.now()/1000
            if (next.state === "setup") root.error = next.detail
            if (next.state === "warm") { root.error = next.detail || ""; choicesFile.reload() }
            if (next.state === "error") {
                root.error = next.detail
                problem.restart()
            } else if (next.state === "ended" || (next.state === "offline" && root.connecting)) {
                farewell.restart()
            }
            root.event = next
            root.history = []
            if (root.busy) { farewell.stop(); problem.stop(); root.error = "" }
        }
    }
    Timer { running: root.busy; repeat: true; interval: 250; onTriggered: root.now = Date.now()/1000 }
    PwObjectTracker { objects: root.mic ? [root.mic] : [] }
    Loader {
        id: meter
        active: root.live && !root.muted
        source: Qt.resolvedUrl("../components/VoicePeak.qml")
    }
    Timer {
        running: meter.active && meter.status === Loader.Ready
        repeat: true
        interval: 40
        onTriggered: {
            const peak = Math.min(1, Math.sqrt(Math.max(0, meter.item.peak - 0.003))*1.85)
            root.history = [peak].concat(root.history.slice(0,45))
        }
    }
}
