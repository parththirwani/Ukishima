"""Project selection is local to this machine. ChatGPT owns projects and trust."""

import json
import os
import sqlite3
import subprocess
import time
from pathlib import Path

if __package__:
    from .voice_models import POWER_LEVELS, Models
else:
    from voice_models import POWER_LEVELS, Models

NO_PROJECT = "Don't work in a project"
PREFIX = "Change project: "


def project_name(node):
    # The accessible name can append a workspace badge, e.g. "Name Workspace".
    return next(
        (c.get_name() for c in node if c and c.get_role_name() == "static"),
        node.get_name(),
    )


def current(picker):
    name = picker.get_name()
    if name == "Choose project":
        return ""
    if name.startswith(PREFIX):
        return name[len(PREFIX) :]
    raise ValueError("ChatGPT's project selector isn't available.")


def folder_hints():
    """Optional display hints, never used to choose a project or modify ChatGPT."""
    base = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex"))
    for db in sorted(
        base.glob("state_*.sqlite"), key=lambda p: p.stat().st_mtime, reverse=True
    ):
        paths = {}
        try:
            con = sqlite3.connect(db.as_uri() + "?mode=ro", uri=True, timeout=0.1)
            try:
                for name, path in con.execute(
                    "SELECT name,path FROM projects JOIN project_roots ON projects.id=project_id ORDER BY project_roots.position"
                ):
                    paths.setdefault(name, []).append(path)
            finally:
                con.close()
            return paths
        except (sqlite3.Error, ValueError):
            continue
    return {}


def store(path, data):
    tmp = path.with_suffix(f".{os.getpid()}.tmp")
    tmp.write_text(json.dumps(data))
    tmp.replace(path)


class Projects:
    def __init__(self, root, run, controls, press):
        self.models = Models(controls, press)
        self.preference = root / "destination.json"
        self.request = run / "project-request.json"
        self.state = run / "destinations.json"
        self.controls = controls
        self.press = press
        self.options = []
        self.selected = None
        self.valid = False
        self.request.unlink(missing_ok=True)

    def show(self, message="", **extra):
        store(
            self.state,
            {
                "items": self.options,
                "model": self.models.selected,
                "models": self.models.options,
                "power": self.models.power,
                "levels": POWER_LEVELS,
                "selected": self.selected,
                "valid": self.valid,
                "message": message,
                **extra,
            },
        )

    def wait(self, condition, timeout=5):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            result = condition(self.controls())
            if result:
                return result
            time.sleep(0.065)
        raise ValueError("ChatGPT didn't confirm the project. Refresh and try again.")

    def menu(self):
        picker = self.wait(lambda c: c.get("project picker"))
        self.press(picker)
        menu = self.wait(lambda c: c if "no project" in c else None)
        # Remote projects arrive just after the first local rows.
        time.sleep(0.22)
        updated = self.controls()
        return updated if "no project" in updated else menu

    def choose(self, name, menu):
        if name == "":
            option = menu["no project"]
        else:
            matches = menu.get("options", {}).get(name, [])
            if len(matches) != 1:
                raise ValueError("Select an available project with a unique name.")
            option = matches[0]
        self.press(option)
        self.wait(
            lambda c: (
                "no project" not in c
                and "project picker" in c
                and current(c["project picker"]) == name
            )
        )
        self.models.current(self.controls())
        self.selected = name
        if not self.preference.exists() or self.preference.read_text() != json.dumps(
            {"name": name}
        ):
            store(self.preference, {"name": name})
        self.valid = True
        self.show()

    def close_menu(self):
        controls = self.controls()
        if "no project" in controls:
            self.press(controls["project picker"])
        elif "project dialog" in controls and "Cancel" in controls:
            self.press(controls["Cancel"])

    def refresh(self, requested=None):
        picker = self.wait(lambda c: c.get("project picker"))
        target = requested
        if target is None:
            target = (
                json.loads(self.preference.read_text())["name"]
                if self.preference.exists()
                else current(picker)
            )
        self.valid = False
        self.selected = target
        menu = self.menu()
        if target and target not in menu.get("options", {}):
            # Give synced projects a chance to arrive on a cold launch.
            for _ in range(10):
                time.sleep(0.15)
                updated = self.controls()
                if "no project" in updated:
                    menu = updated
                if target in menu.get("options", {}):
                    break
        hints = folder_hints()
        self.options = [{"name": "", "paths": [], "duplicate": False}]
        for name, nodes in menu.get("options", {}).items():
            self.options.append(
                {
                    "name": name,
                    "paths": hints.get(name, []),
                    "duplicate": len(nodes) > 1,
                }
            )
        self.choose(target, menu)

    def select(self, name=None):
        try:
            self.refresh(name)
        except (ValueError, RuntimeError, KeyError, OSError) as error:
            self.close_menu()
            self.valid = False
            self.show(str(error))

    def ready(self):
        if not self.valid:
            self.show("Choose a project before starting Voice.")
            return False
        picker = self.controls().get("project picker")
        if picker is None or current(picker) != self.selected:
            self.select(self.selected)
        return self.valid

    def wait_for_folder(self, timeout=120):
        deadline = time.monotonic() + timeout
        seen = False
        closed = None
        while time.monotonic() < deadline:
            if self.take() == ["cancel"]:
                raise ValueError("Folder setup cancelled.")
            items = self.controls()
            if items.get("source folder"):
                return items["source folder"]
            if items.get("chooser open"):
                seen = True
                closed = None
            elif seen:
                closed = closed or time.monotonic()
                if time.monotonic() - closed > 1:
                    raise ValueError("Folder setup cancelled.")
            time.sleep(0.15)
        raise ValueError("Folder selection timed out.")

    def add_folder(self):
        # Use ChatGPT's own Add action. The desktop portal lets the user pick a
        # directory. Never grant trust until they confirm the exact displayed path.
        menu = self.menu()
        self.press(menu["new project"])
        self.press(self.wait(lambda c: c.get("Add") if "project dialog" in c else None))
        self.show("Choose a folder in the system dialog.", pending=True)
        folder = self.wait_for_folder()
        name = folder
        i = 2
        while name in menu.get("options", {}) or name in ("New project", NO_PROJECT):
            name = f"{folder} ({i})"
            i += 1
        entry = self.wait(lambda c: c.get("Project name"))
        entry.grab_focus()
        # This process only has access to the app's private X display.
        subprocess.run(
            ["xdotool", "key", "ctrl+a", "type", "--", name], check=True, timeout=5
        )
        self.wait(lambda c: c.get("project title") == name)
        self.press(self.controls()["Create project"])
        result = self.wait(
            lambda c: c if "Trust folder" in c or "project picker" in c else None, 12
        )
        if "Trust folder" in result:
            path = result.get("trust path")
            if not path:
                raise ValueError("Could not verify the folder. Add it in ChatGPT.")
            self.show(
                "ChatGPT can read, edit and execute files here. Folder settings can run code.",
                trust=path,
                pending=True,
            )
            deadline = time.monotonic() + 120
            while time.monotonic() < deadline:
                action = self.take()
                if action:
                    if action != ["trust", path]:
                        raise ValueError("Folder setup cancelled.")
                    latest = self.controls()
                    if latest.get("trust path") != path:
                        raise ValueError("The folder changed. Please try again.")
                    self.press(latest["Trust folder"])
                    break
                time.sleep(0.1)
            else:
                raise ValueError("Folder confirmation timed out.")
        self.wait(lambda c: c.get("project picker"), 12)
        self.refresh(name)

    def take(self):
        if not self.request.exists():
            return None
        claimed = self.request.with_suffix(".claimed")
        try:
            self.request.replace(claimed)
        except FileNotFoundError:
            return None
        try:
            return json.loads(claimed.read_text())
        finally:
            claimed.unlink(missing_ok=True)

    def poll(self):
        action = self.take()
        if not action:
            return False
        try:
            if action[0] == "model" and len(action) in (1, 2):
                self.models.choose(*action[1:])
                self.show()
            elif action[0] == "power" and len(action) == 2:
                self.models.set_power(action[1])
                self.show()
            elif action == ["browse"]:
                self.add_folder()
            elif action == ["refresh"]:
                self.select()
            elif len(action) == 2 and action[0] == "select":
                self.select(action[1])
        except (
            ValueError,
            RuntimeError,
            KeyError,
            OSError,
            subprocess.SubprocessError,
        ) as error:
            self.close_menu()
            self.show(str(error))
        return True
