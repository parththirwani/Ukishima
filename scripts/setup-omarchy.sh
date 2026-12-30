#!/usr/bin/env bash
# Integrate only in a live Omarchy login. Other Hyprland setups use launch.sh.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
units="$HOME/.config/systemd/user"
[[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && -n ${XDG_RUNTIME_DIR:-} ]] || exit 0
command -v omarchy >/dev/null || exit 0
if [[ $root == "$HOME/.local/share/quickshell/ukishima" ]]; then
    if ! command -v quickshell >/dev/null; then
        echo "Quickshell is required. Install it with omarchy pkg add quickshell and rerun the installer." >&2
        exit 1
    fi
    if [[ -f "$units/ukishima.service" ]] && cmp -s "$root/scripts/ukishima.service" "$units/ukishima.service"; then
        systemctl --user enable --now ukishima.service
    elif [[ ! -e "$units/ukishima.service" ]] && ! grep -qi ukishima "$HOME"/.config/hypr/autostart.{lua,conf} 2>/dev/null && ! qs ipc -p "$root" show >/dev/null 2>&1; then
        mkdir -p "$units"
        install -m644 "$root/scripts/ukishima.service" "$units/ukishima.service"
        systemctl --user daemon-reload
        systemctl --user enable --now ukishima.service
    fi
fi
if ! "$root/scripts/setup-voice.sh" --auto; then
    echo "Open the island's wave icon and choose Set up Voice to finish setup."
fi
