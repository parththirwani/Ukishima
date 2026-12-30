# 浮島 Ukishima

> A dynamic-island Quickshell shell for Hyprland.

Ukishima (浮島, *"floating island"*) is a widget layer for Hyprland built around a morphing pill at the top of every monitor that expands in place into a control centre, plus a floating macOS-style 泊 dock at the bottom edge for pinned and running apps. On Omarchy, Voice setup backs up your bindings and adds a managed shortcut include.

## Preview

<p align="center">
<a href="https://youtu.be/5aSVFX3FqvM">
  <img src="https://img.youtube.com/vi/5aSVFX3FqvM/maxresdefault.jpg" width="80%" alt="Ukishima demo on YouTube">
</a>
</p>

## Features

- **Dynamic island** — one morphing pill per monitor; every module grows its own surface out of it, in place.
- **泊 Dock** — pinned and running apps with hover magnification and multi-window previews (no cursor warp), auto-hide, and its own theme (Light / Dark / Dynamic / Manual) and glass.
- **Surfaces** — launcher, weather, calendar, media, mixer, wallpaper strip + wallhaven search, screen recorder, clipboard, wifi, bluetooth, battery, power menu, system monitor, notifications, OSD, toasts, scratchpad, settings.
- **Wallpapers** — shuffled `awww` bag, live `mpvpaper` videos, per-wallpaper fit, and a palette that retints the UI.
- **ChatGPT Voice** — a microphone waveform, call timer, standby countdown, call controls and editable shortcuts inside the island.
- **Extras** — night light, game mode, keep-awake, in-app updater.

## Requirements

- Linux + Wayland, **Hyprland** (recent 0.4x/0.5x)
- **Quickshell** 0.3.0+ (Hyprland, Wayland and Io modules)
- CLI tools — the installer checks them; see [DEPENDENCIES](DEPENDENCIES.md)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/parththirwani/Ukishima/master/remote-install.sh | bash
```

Run this from a terminal inside your Omarchy session. It installs this fork under `~/.local/share/quickshell/ukishima`, checks dependencies and starts the island as a user service on a fresh Omarchy setup. It preserves existing Ukishima startup arrangements. Skip the manual launch instructions below if the service is running.

Rerun the installer to update. An unmodified upstream checkout can move to this fork by fast-forward. If you have local edits or a divergent history, back up the installation before switching. The built-in updater follows the checkout’s `origin/master`.

## ChatGPT Voice on Omarchy

1. Hover over the island and click the **wave icon** beside the clock. Select **Set up Voice** if prompted. The same setup runs from `~/.local/share/quickshell/ukishima/scripts/setup-voice.sh`.
2. If ChatGPT is missing, setup offers the [official OpenAI Arch installer](https://developers.openai.com/codex/linux/linux-app). This installs a signed package repository and runs a **full system upgrade** with confirmation. Setup also offers the [Voice dependencies](DEPENDENCIES.md) through pacman.
3. Sign in and complete onboarding when the desktop app opens. Quit the setup window with **Ctrl+Q**. The island shows **Ready** when the hidden desktop profile has loaded.
4. In the Voice panel, open **Project for new chats**. Search by project name or local folder path, choose **No project**, or use **Choose a new folder…** to create a ChatGPT project from a folder. Review the exact path if ChatGPT asks for trust. Trust lets ChatGPT read, edit and execute files there. Pick only folders you trust.
5. Between calls, open **GPT model** in the Voice panel. The island reads the models offered by your ChatGPT account and checks the selection in the desktop app. **Default** lets ChatGPT pick a model. ChatGPT controls which model handles real-time audio.
6. Choose **Power** below the model between calls. The highlighted level reflects the desktop composer. Changing models may reset power, and some models may skip levels.

Voice starts with the desktop app’s current selection. Each machine remembers its own choice. End the call before changing projects. A renamed, missing or duplicate project must be reselected or renamed before calling. Folder paths are optional display hints from local ChatGPT metadata. Selection uses the desktop app’s project picker.

| Action | Default shortcut |
| --- | --- |
| Start a new chat, mute, or resume | Super + Shift + V |
| End immediately or cancel startup | Super + Shift + C |

Open **Keyboard shortcuts** in the Voice panel to assign each action separately. Setup replaces Omarchy’s Calendar shortcut on Super + Shift + C. Other occupied defaults get an extra modifier when available. Check the panel for the actual keys. The installer backs up `~/.config/hypr/bindings.lua` or `bindings.conf` before adding its include.

The desktop app preloads on a private local display at login. A fresh call needs time to connect. Wait for **Listening**. The waveform shows local input on the default PipeWire microphone. Muting keeps the call connected for up to five minutes and may use Voice quota or keep Bluetooth audio in call mode. Hang up to release the mic immediately. Resuming keeps the same conversation. After hangup, Ukishima closes the hidden desktop to release the conversation for editing in the regular app. It takes a few seconds to preload again. The next call starts a new chat in the selected destination.

If startup stalls or the hidden app exits while connecting, Voice can restart it and retry once in the same project. Use **Hang up** or **Cancel** to stop a pending call. Repeated start presses while connecting are ignored. A lost live or muted call never reconnects automatically.

Voice requires the Linux ChatGPT desktop app with Voice enabled, an active AT-SPI session and a current Quickshell build for live peaks. It uses English accessibility labels and the desktop app’s session-start event. If the event is missing, stable in-call controls and a recording stream owned by the hidden app can confirm startup when `pactl` is available. Desktop controls can change between releases. No browser, API key, headset-specific driver or copied sign-in data is needed.

If setup stalls, run `journalctl --user -u chatgpt-voice.service -n 30` and rerun setup. To remove only the Voice service and shortcuts, run `~/.local/share/quickshell/ukishima/scripts/setup-voice.sh --remove`. The ChatGPT app and its profile remain installed.

## Use

- **Launch / auto-launch** through **`launch.sh`** — it adds jemalloc decay settings so memory stays near the live working set instead of the session peak (~250 MB RSS):

  ```conf
  exec-once = ~/.local/share/quickshell/ukishima/launch.sh
  ```

  (Lua: `hl.exec_cmd("~/.local/share/quickshell/ukishima/launch.sh")`)

- **Wallpaper daemon** — `exec-once = awww-daemon` beside the launch line, so the wallpaper is painted without waiting on the daemon to come up.

- **Keybinds** — every surface answers over quickshell IPC (target `ukishima`; empty monitor arg = focused):

  ```conf
  bind = SUPER, SHIFT+W, exec, qs -p ~/.local/share/quickshell/ukishima ipc call ukishima wallpaper ""
  bind = SUPER, SHIFT+X, exec, qs -p ~/.local/share/quickshell/ukishima ipc call ukishima clipboard ""
  bind = SUPER, SHIFT+S, exec, qs -p ~/.local/share/quickshell/ukishima ipc call ukishima scratch ""
  bind = SUPER, slash,   exec, qs -p ~/.local/share/quickshell/ukishima ipc call ukishima launcher ""
  bind = SUPER, N,       exec, qs -p ~/.local/share/quickshell/ukishima ipc call ukishima notifications ""
  ```

  ```lua
  hl.bind(var_mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("qs -p ~/.local/share/quickshell/ukishima ipc call ukishima wallpaper \"\""))
  hl.bind(var_mainMod .. " + SHIFT + X", hl.dsp.exec_cmd("qs -p ~/.local/share/quickshell/ukishima ipc call ukishima clipboard \"\""))
  hl.bind(var_mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("qs -p ~/.local/share/quickshell/ukishima ipc call ukishima scratch \"\""))
  hl.bind(var_mainMod .. " + slash",     hl.dsp.exec_cmd("qs -p ~/.local/share/quickshell/ukishima ipc call ukishima launcher \"\""))
  hl.bind(var_mainMod .. " + N",         hl.dsp.exec_cmd("qs -p ~/.local/share/quickshell/ukishima ipc call ukishima notifications \"\""))
  ```

  Other handlers: mixer, calendar, media, power, battery, sysmon, recorder, gameMode, peek, hide, page …

- **Lock** is a script rather than an IPC surface, so it gets its own bind:

  ```conf
  bind = SUPER, L, exec, ~/.local/share/quickshell/ukishima/scripts/lock.sh
  ```

  ```lua
  hl.bind(var_mainMod .. " + L", hl.dsp.exec_cmd("/home/username/.local/share/quickshell/ukishima/scripts/lock.sh"))
  ```

  It uses `hyprlock` if you have it, otherwise its own Quickshell lockscreen — set the backend under **Lock** in settings. Point it at your own `hyprlock.conf` if you'd rather configure the lock your own way.

- **Uninstall**:

  ```bash
  curl -fsSL https://raw.githubusercontent.com/parththirwani/Ukishima/master/uninstall.sh | bash
  ```

  Removes program files, all state and caches (`~/.local/state/ukishima*`, `~/.cache/ukishima`), and stops any running instance. Then drop the auto-launch line, keybinds and packages you added.

## Credits

Built on top of [**Ricelin**](https://github.com/Gakuseei/Ricelin) by [**Gakuseei**](https://github.com/Gakuseei) — the pill concept, the morphing-surface architecture and most of the original codebase. All credit for the base code goes to the original author.