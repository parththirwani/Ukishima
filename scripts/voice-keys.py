#!/usr/bin/python
"""Generate a single managed include for Lua or legacy Hyprland configurations."""

import json
import re
import subprocess
import sys
from pathlib import Path
from time import sleep

directory = Path.home() / ".config/hypr"
lua = (directory / "hyprland.lua").exists() or not (
    directory / "hyprland.conf"
).exists()
suffix = ".lua" if lua else ".conf"
dest = directory / ("chatgpt-voice" + suffix)
bindings = directory / ("bindings" + suffix)
marker = "--" if lua else "#"
include = (
    'dofile(os.getenv("HOME") .. "/.config/hypr/chatgpt-voice.lua")'
    if lua
    else "source = ~/.config/hypr/chatgpt-voice.conf"
)
default = ["SUPER + SHIFT + V"] * 3 + ["SUPER + SHIFT + C"]
labels = ["Start", "Mute", "Resume", "End"]
mods = {"SUPER": 64, "CTRL": 4, "ALT": 8, "SHIFT": 1}


def ctl(*args):
    return subprocess.check_output(["hyprctl", *args], text=True).strip()


def parse(combo):
    *prefix, key = combo.split(" + ")
    if (
        not re.fullmatch(r"[A-Z0-9]|F(?:[1-9]|1[0-2])", key)
        or not prefix
        or any(x not in mods for x in prefix)
    ):
        raise ValueError("Use a modifier with a letter, number or F1–F12.")
    return sum(mods[x] for x in set(prefix)), key


def conflict(combo, live):
    mask, key = parse(combo)
    for b in live:
        if b["modmask"] != mask or b["key"].upper() != key or b.get("submap"):
            continue
        desc = b.get("description", "")
        if desc.endswith("ChatGPT Voice") or (
            combo == default[3] and desc == "Calendar"
        ):
            continue
        return desc or "another command"
    return None


def available(live, key):
    for prefix in [
        "SUPER + SHIFT",
        "SUPER + CTRL + SHIFT",
        "SUPER + ALT + SHIFT",
        "SUPER + CTRL + ALT + SHIFT",
    ]:
        combo = prefix + " + " + key
        if not conflict(combo, live):
            return combo
    raise ValueError("No free Voice shortcut for " + key)


def render(keys, live):
    if len(keys) != 4 or len(set(keys)) != len(set(map(parse, keys))):
        raise ValueError("Choose valid shortcuts.")
    lines = [marker + " " + json.dumps(keys), marker + " Managed by Ukishima Voice"]
    for combo in dict.fromkeys(keys):
        actions = [i for i, c in enumerate(keys) if c == combo]
        if 3 in actions and len(actions) > 1:
            raise ValueError("Hang up needs a separate shortcut.")
        existing = conflict(combo, live)
        if existing:
            raise ValueError("Already in use by " + existing + ".")
        if combo == default[3]:
            lines.append(
                'hl.unbind("SUPER + SHIFT + C")' if lua else "unbind = SUPER SHIFT, C"
            )
        arg = "--end" if actions == [3] else "--keys " + "".join(map(str, actions))
        label = "/".join(labels[i] for i in actions) + " ChatGPT Voice"
        cmd = "$HOME/.local/bin/ukishima-voice " + arg
        if lua:
            lines.append(f'o.bind("{combo}", "{label}", "{cmd}")')
        else:
            *parts, key = combo.split(" + ")
            lines.append(f"bindd = {' '.join(parts)}, {key}, {label}, exec, {cmd}")
    return "\n".join(lines) + "\n"


def atomic(path, content):
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(content)
    tmp.replace(path)


def managed():
    if not dest.exists():
        return None
    text = dest.read_text()
    if marker + " Managed by Ukishima Voice" not in text.splitlines():
        raise ValueError("Refusing to overwrite an unmanaged shortcut file.")
    return text


def update(args):
    old = managed()
    keys = json.loads(old.splitlines()[0][len(marker) + 1 :]) if old else default
    if not args:
        return keys
    if not bindings.is_file():
        raise ValueError("Cannot find Omarchy " + str(bindings))
    before = bindings.read_text()
    if args == ["remove"]:
        if old:
            bindings.write_text(
                "".join(
                    line for line in before.splitlines(True) if line.strip() != include
                )
            )
            dest.unlink()
            ctl("reload")
        return []
    live = json.loads(ctl("-j", "binds"))
    if args == ["install"]:
        if not old:
            keys = [available(live, "V")] * 3 + [available(live, "C")]
    elif args == ["reset"]:
        keys = default
    else:
        keys[int(args[0])] = args[1]
    content = render(keys, live)
    if ctl("configerrors"):
        raise ValueError("Resolve existing Hyprland configuration errors first.")
    add = include not in before.splitlines()
    try:
        atomic(dest, content)
        if add:
            import shutil
            from datetime import datetime

            shutil.copy2(
                bindings,
                str(bindings) + ".bak." + datetime.now().strftime("%Y%m%d%H%M%S%f"),
            )
            with bindings.open("a") as file:
                file.write(
                    ("" if not before or before.endswith("\n") else "\n")
                    + include
                    + "\n"
                )
        ctl("reload")
        sleep(0.4)
        if ctl("configerrors"):
            raise ValueError("Hyprland rejected the change.")
        applied = {
            (b["modmask"], b["key"].upper())
            for b in json.loads(ctl("-j", "binds"))
            if b.get("description", "").endswith("ChatGPT Voice")
        }
        if applied != set(map(parse, keys)):
            raise ValueError("Could not verify the shortcuts.")
    except Exception:
        if add:
            bindings.write_text(before)
        if old is None:
            dest.unlink(missing_ok=True)
        else:
            atomic(dest, old)
        ctl("reload")
        raise
    return keys


if __name__ == "__main__":
    try:
        print(
            json.dumps(
                {
                    "keys": update(sys.argv[1:]),
                    "installed": (Path.home() / ".local/bin/ukishima-voice").is_file(),
                }
            )
        )
    except (ValueError, IndexError, OSError, subprocess.SubprocessError) as e:
        print(json.dumps({"error": str(e)}))
        sys.exit(1)
