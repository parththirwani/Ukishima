#!/usr/bin/env bash
set -eu

REPO="https://github.com/parththirwani/Ukishima.git"
INSTALL_ROOT="${HOME}/.local/share/quickshell/ukishima"

if [ -d "$INSTALL_ROOT" ]; then
  printf '\033[1;33mUkishima is already installed at %s\033[0m\n' "$INSTALL_ROOT"
  printf 'Pulling latest changes...\n'
  origin=$(git -C "$INSTALL_ROOT" config --get remote.origin.url)
  case "$origin" in
    *github.com[:/]parththirwani/Ukishima|*github.com[:/]parththirwani/Ukishima.git)
      git -C "$INSTALL_ROOT" pull --ff-only origin master ;;
    *github.com[:/]amanhex/Ukishima|*github.com[:/]amanhex/Ukishima.git)
      # Migrate only an unmodified ancestor. Keep divergent installations intact.
      if [[ -n $(git -C "$INSTALL_ROOT" status --porcelain) ]]; then
        echo "Local changes found. Back them up before switching to the Voice fork." >&2
        exit 1
      fi
      git -C "$INSTALL_ROOT" fetch "$REPO" master
      if ! git -C "$INSTALL_ROOT" merge-base --is-ancestor HEAD FETCH_HEAD; then
        echo "This checkout has diverged from the Voice fork. Leaving local history unchanged." >&2
        exit 1
      fi
      git -C "$INSTALL_ROOT" merge --ff-only FETCH_HEAD
      git -C "$INSTALL_ROOT" remote set-url origin "$REPO" ;;
    *) echo "Existing Ukishima uses another remote. Leaving it unchanged." >&2; exit 1 ;;
  esac
else
  printf 'Cloning Ukishima...\n'
  git clone --depth 1 --branch master "$REPO" "$INSTALL_ROOT"
fi

warn() { printf '  \033[1;33m%s\033[0m\n' "$*"; }

printf '\nChecking dependencies...\n'

# The dependency list lives in dependencies.json, which the shell's post-update
# report and DEPENDENCIES.md also read, so an update that adds a requirement
# cannot leave the installer still describing the old set. This runs after the
# clone/pull above, so it always reports against the manifest just fetched.
#
# The `|| dep_rc=$?` form is deliberate: it keeps `set -e` from killing the
# installer on a *missing dependency*, which is a reportable state, not a
# failure of the installer.
missing=0
dep_rc=0
"$INSTALL_ROOT/scripts/check-deps.sh" --install || dep_rc=$?
case "$dep_rc" in
  0) ;;
  1) missing=1 ;;
  *)
    missing=1
    warn "could not read dependencies.json — the full list was not checked"
    ;;
esac

"$INSTALL_ROOT/scripts/setup-omarchy.sh"
IPC_PREFIX="qs -p $INSTALL_ROOT"

printf '
\033[1;32mUkishima installed!\033[0m

Manual configuration for other Hyprland setups (skip auto-launch if already managed by systemd):

  Auto-launch (lower-memory launcher):
    exec-once = %s/launch.sh

  Wallpaper daemon — start it here rather than letting the shell start it, so
  it is already up when the shell restores your wallpaper (no ~1s delay):
    exec-once = awww-daemon

  Keybinds (hyprlang):
    bind = SUPER, SHIFT+W, exec, %s ipc call ukishima wallpaper ""
    bind = SUPER, SHIFT+X, exec, %s ipc call ukishima clipboard ""
    bind = SUPER, SHIFT+S, exec, %s ipc call ukishima scratch ""
    bind = SUPER, slash,   exec, %s ipc call ukishima launcher ""
    bind = SUPER, L,       exec, %s/scripts/lock.sh

  Keybinds (lua):
    hl.bind(var_mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("%s ipc call ukishima wallpaper \\\"\\\""))
    hl.bind(var_mainMod .. " + SHIFT + X", hl.dsp.exec_cmd("%s ipc call ukishima clipboard \\\"\\\""))
    hl.bind(var_mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("%s ipc call ukishima scratch \\\"\\\""))
    hl.bind(var_mainMod .. " + slash",     hl.dsp.exec_cmd("%s ipc call ukishima launcher \\\"\\\""))
    hl.bind(var_mainMod .. " + L",         hl.dsp.exec_cmd("%s/scripts/lock.sh"))

  Lock is a script, not an IPC surface. It uses hyprlock if you have it,
  otherwise its own Quickshell lockscreen — set the backend under Lock in
  settings once it is running.

  Launch manually:
    quickshell --config %s

  State: ~/.local/state/ukishima
  Cache: ~/.cache/ukishima
' "$INSTALL_ROOT" "$IPC_PREFIX" "$IPC_PREFIX" "$IPC_PREFIX" "$IPC_PREFIX" "$INSTALL_ROOT" "$IPC_PREFIX" "$IPC_PREFIX" "$IPC_PREFIX" "$IPC_PREFIX" "$INSTALL_ROOT" "$INSTALL_ROOT"

[ "$missing" -eq 0 ] || printf '\n\033[1;31mSome core dependencies are missing — install them for full functionality.\033[0m\n' >&2
