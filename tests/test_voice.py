"""Exercise setup in a disposable Omarchy home, without touching a live compositor."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HYPRCTL = r"""#!/usr/bin/python3
import json, os, re, sys
from pathlib import Path
root=Path.home()/".config/hypr"
if "configerrors" in sys.argv and (root/"fail").exists() and (root/"reload").exists():
    print("broken")
elif "reload" in sys.argv:
    (root/"reload").touch()
elif "binds" in sys.argv:
    rows=[dict(modmask=65,key="V",description="Clipboard"),dict(modmask=65,key="C",description="Calendar")]
    for f in root.glob("chatgpt-voice.*"):
        for line in f.read_text().splitlines():
            if line.startswith("o.bind"):
                combo,desc=re.findall('"([^"]+)"',line)[:2]
                *mods,key=combo.split(" + ")
            elif line.startswith("bindd"):
                left,key,desc,*_=line.split(", ")
                mods=left.split(" = ")[1].split()
            else:
                continue
            mask=sum({"SUPER":64,"CTRL":4,"SHIFT":1,"ALT":8}[x] for x in mods)
            rows.append(dict(key=key,modmask=mask,description=desc))
    print(json.dumps(rows))
"""


class VoiceSetup(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / ".local/bin"
        self.hypr = self.home / ".config/hypr"
        self.root = self.home / ".local/share/quickshell/ukishima"
        self.bin.mkdir(parents=True)
        self.hypr.mkdir(parents=True)
        shutil.copytree(ROOT / "scripts", self.root / "scripts")
        self.env = dict(
            os.environ,
            HOME=str(self.home),
            PATH=str(self.bin) + ":/usr/bin",
            XDG_RUNTIME_DIR=str(self.home),
            HYPRLAND_INSTANCE_SIGNATURE="test",
        )
        for name in (
            "omarchy",
            "quickshell",
            "qs",
            "chatgpt",
            "xdotool",
            "xauth",
            "wpctl",
            "Xvfb",
            "systemctl",
            "hyprctl",
            "python3",
        ):
            f = self.bin / name
            script = "#!/bin/sh\nexit 0\n"
            if name == "hyprctl":
                script = HYPRCTL
            if name == "qs":
                script = "#!/bin/sh\nexit 1\n"
            if name == "systemctl":
                script = '#!/bin/sh\necho "$@" >> "$HOME/services"\n'
            if name == "python3":
                script = (
                    '#!/bin/sh\n[ "$1" = "-c" ] && exit 0\nexec /usr/bin/python3 "$@"\n'
                )
            f.write_text(script)
            f.chmod(0o755)

    def invoke(self, *args, ok=True):
        p = subprocess.run(
            [self.root / "scripts" / args[0], *args[1:]],
            env=self.env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(p.returncode == 0, ok, p.stderr + p.stdout)
        return p.stdout

    def test_install_upgrade_and_remove(self):
        for suffix in ["lua", "conf"]:
            with self.subTest(suffix=suffix):
                main = self.hypr / ("hyprland." + suffix)
                main.touch()
                binds = self.hypr / ("bindings." + suffix)
                binds.write_text("keep me\n")
                self.invoke("setup-omarchy.sh")
                self.assertTrue((self.bin / "ukishima-voice").is_file())
                self.assertIn(
                    "enable --now ukishima.service",
                    (self.home / "services").read_text(),
                )
                self.assertIn(
                    "restart chatgpt-voice.service",
                    (self.home / "services").read_text(),
                )
                data = self.hypr / ("chatgpt-voice." + suffix)
                self.assertIn("SUPER + CTRL + SHIFT + V", data.read_text())
                self.invoke("voice-keys.py", "1", "ALT + SHIFT + F10")
                self.invoke("setup-omarchy.sh")
                self.assertIn("ALT + SHIFT + F10", data.read_text())
                self.assertEqual(binds.read_text().count("chatgpt-voice."), 1)
                saved = data.read_text()
                for key in (
                    "SUPER + SHIFT + V",
                    "SUPER + SHIFT + C",
                    "ALT + Q;echo bad",
                ):
                    result = self.invoke("voice-keys.py", "0", key, ok=False)
                    self.assertIn("error", json.loads(result))
                self.assertEqual(saved, data.read_text())
                self.invoke("setup-voice.sh", "--remove")
                self.assertFalse(data.exists())
                self.assertFalse((self.bin / "ukishima-voice").is_symlink())
                self.assertEqual(binds.read_text().strip(), "keep me")
                main.unlink()

    def test_failed_reload_rolls_back(self):
        (self.hypr / "fail").touch()
        b = self.hypr / "bindings.lua"
        b.write_text("original")
        self.invoke("voice-keys.py", "install", ok=False)
        self.assertEqual(b.read_text(), "original")
        self.assertFalse((self.hypr / "chatgpt-voice.lua").exists())

    def test_active_call_and_unmanaged_files_are_preserved(self):
        d = self.home / "chatgpt-voice"
        d.mkdir()
        (d / "status").write_text("listening")
        self.invoke("setup-voice.sh", "--auto", ok=False)
        self.assertFalse((self.bin / "ukishima-voice").exists())
        custom = self.hypr / "chatgpt-voice.lua"
        custom.write_text("unrelated user file")
        self.invoke("voice-keys.py", "install", ok=False)
        self.assertEqual(custom.read_text(), "unrelated user file")


if __name__ == "__main__":
    unittest.main()
