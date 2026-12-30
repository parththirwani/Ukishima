#!/usr/bin/env bash
# The installer can wire up an existing desktop installation without a prompt.
# Only explicit, interactive setup offers package installation and sign-in.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
export PATH="$HOME/.local/bin:$PATH"
link="$HOME/.local/bin/ukishima-voice"
units="$HOME/.config/systemd/user"
unit=chatgpt-voice.service
profile="$HOME/.local/share/chatgpt-voice"
mode=${1:---setup}
ask() {
    local answer
    [[ -t 0 ]] && read -r -p "$1 [y/N] " answer && [[ $answer == [yY] ]]
}
if [[ $mode == --remove ]]; then
    if [[ $(readlink "$link" || :) == "$here/chatgpt-voice" ]]; then
        systemctl --user disable --now "$unit"
        python3 "$here/voice-keys.py" remove
        rm -f -- "$link"
        if cmp -s "$units/$unit" "$here/$unit"; then rm -f -- "$units/$unit"; fi
        systemctl --user daemon-reload
    fi
    exit 0
fi
[[ $mode == --auto || $mode == --setup ]] || exit 2
# Verify with the same interpreter used by the background service.
unset PYTHONHOME PYTHONPATH

if [[ -e "$link" || -L "$link" ]]; then
    [[ $(readlink "$link" || :) == "$here/chatgpt-voice" ]] || { echo "Existing $link is not managed by this checkout." >&2; exit 1; }
fi
if [[ -e "$units/$unit" ]] && ! cmp -s "$here/$unit" "$units/$unit" && ! grep -qE '^ExecStart=%h/.local/bin/(ukishima-voice|chatgpt-voice) --session$' "$units/$unit"; then
    echo "Existing $unit is not a Ukishima Voice service." >&2
    exit 1
fi
case $(cat "${XDG_RUNTIME_DIR:?Log in to Omarchy first}/chatgpt-voice/status" 2>/dev/null || :) in
    connecting|listening|standby)
        if systemctl --user is-active --quiet "$unit"; then
            echo "End the current Voice call before updating the service." >&2
            exit 1
        fi ;;
esac

deps() {
    (command -v Xvfb >/dev/null || [[ -x "$profile/usr/bin/Xvfb" ]]) &&
        command -v xauth >/dev/null && command -v xdotool >/dev/null &&
        command -v wpctl >/dev/null && command -v busctl >/dev/null &&
        /usr/bin/python3 -c 'import gi; gi.require_version("Atspi","2.0"); from gi.repository import Atspi' 2>/dev/null
}
if ! command -v chatgpt >/dev/null; then
    if [[ $mode == --setup ]] && ask "Install ChatGPT from OpenAI's signed Arch repository? This runs a full system upgrade."; then
        tmp=$(mktemp)
        trap 'rm -f "$tmp"' EXIT
        curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fL -o "$tmp" https://persistent.oaistatic.com/codex-app-prod/linux/install-arch.sh
        sudo bash "$tmp"
    fi
    command -v chatgpt >/dev/null || { echo "ChatGPT desktop is missing. Choose Set up Voice in the island." >&2; exit 1; }
fi
if ! deps; then
    if [[ $mode == --setup ]] && ask "Install the missing Voice dependencies with pacman?"; then
        sudo pacman -S --needed xorg-server-xvfb xorg-xauth xdotool python-gobject at-spi2-core wireplumber
    fi
    deps || { echo "Missing Voice dependencies. Choose Set up Voice in the island." >&2; exit 1; }
fi
mkdir -p "$HOME/.local/bin" "$units" "$profile/config"
if [[ $mode == --setup ]]; then
    echo "Sign in to ChatGPT, finish onboarding and create a project named projects."
    echo "Select ~/projects as its source only if you trust that folder. Quit ChatGPT with Ctrl+Q when done."
    if ask "Open the Voice desktop profile now?"; then
        systemctl --user stop "$unit" 2>/dev/null || :
        XDG_CONFIG_HOME="$profile/config" chatgpt --lang=en-US
    fi
fi
ln -sfn "$here/chatgpt-voice" "$link"
if [[ -f "$units/$unit" ]] && ! cmp -s "$units/$unit" "$here/$unit"; then
    cp -p "$units/$unit" "$units/$unit.bak.$(date +%s)"
fi
install -m644 "$here/$unit" "$units/$unit"
systemctl --user daemon-reload
systemctl --user enable "$unit"
systemctl --user restart "$unit"
if ! python3 "$here/voice-keys.py" install; then
    echo "Voice buttons are available. Check Hyprland, then retry setup to enable shortcuts." >&2
    exit 1
fi
echo "Voice is starting. Use the wave icon in Ukishima for call controls and shortcuts."
