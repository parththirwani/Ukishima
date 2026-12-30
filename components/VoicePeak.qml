import Quickshell.Services.Pipewire

// Loaded only while listening. Older Quickshell builds can still show controls.
PwNodePeakMonitor {
    node: Pipewire.defaultAudioSource
    enabled: true
}
