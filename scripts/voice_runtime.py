"""Local Voice commands and per-call readiness checks."""

import fcntl
import json
import subprocess
import time
from contextlib import contextmanager
from pathlib import Path

from voice_projects import store


def now():
    # Include suspend time in request and standby deadlines.
    return time.clock_gettime(time.CLOCK_BOOTTIME)


class Commands:
    def __init__(self, directory):
        self.directory = directory
        self.stop = directory / "stop"
        self.request = directory / "request"
        self.status = directory / "status"
        self.selecting = directory / "selecting"
        self.project = directory / "project-request.json"

    @contextmanager
    def locked(self):
        with (self.directory / "lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            yield

    def phase(self):
        return self.status.read_text() if self.status.exists() else "offline"

    def mark(self, phase):
        with self.locked():
            self._status(phase)
            if phase == "loading":
                self.selecting.unlink(missing_ok=True)
            if phase == "warm":
                self.stop.unlink(missing_ok=True)

    def _status(self, phase):
        tmp = self.directory / "status.tmp"
        tmp.write_text(phase)
        tmp.replace(self.status)

    def send(self, args):
        with self.locked():
            phase = self.phase()
            if args == ["--end"]:
                self.request.unlink(missing_ok=True)
                self.stop.touch()
                return False
            if args[:1] == ["--project"]:
                if phase == "warm" and not self.request.exists():
                    if self.selecting.exists() and args[1:2] not in (
                        ["trust"],
                        ["cancel"],
                    ):
                        return False
                    if args[1:2] in (["select"], ["browse"], ["model"], ["power"]):
                        self.selecting.touch()
                    store(self.project, args[1:])
                return False
            action = {"listening": "1", "standby": "2"}.get(phase, "0")
            if args[:1] == ["--keys"] and action not in args[1]:
                return False
            if (
                self.selecting.exists()
                or phase == "connecting"
                or (self.stop.exists() and action != "0")
            ):
                return False
            stamp = self.directory / "last-press"
            t = now()
            if stamp.exists() and 0 <= t - float(stamp.read_text() or 0) < 0.45:
                return False
            stamp.write_text(str(t))
            if phase == "warm":
                self.stop.unlink(missing_ok=True)
            store(self.request, [action, t])
            return True

    def take(self, action):
        if not self.request.exists():
            return None
        with self.locked():
            if not self.request.exists() or (action == "0" and self.project.exists()):
                return None
            try:
                kind, t = json.loads(self.request.read_text())
                if (
                    kind == action
                    and not self.stop.exists()
                    and 0 <= now() - t < (25 if action == "0" else 3)
                ):
                    if action == "0":
                        self._status("connecting")
                    return t
            except (TypeError, ValueError):
                pass
            finally:
                self.request.unlink(missing_ok=True)
        return None


def descendant(pid, parent):
    seen = set()
    while pid > 1 and pid not in seen:
        if pid == parent:
            return True
        seen.add(pid)
        pid = int(Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[1])
    return False


def recording(parent):
    try:
        streams = json.loads(
            subprocess.check_output(
                ["pactl", "-f", "json", "list", "source-outputs"],
                timeout=0.65,
                stderr=subprocess.DEVNULL,
            )
        )
        for stream in streams:
            if stream.get("corked") is False and stream.get("mute") is False:
                try:
                    if descendant(
                        int(stream["properties"]["application.process.id"]), parent
                    ):
                        return True
                except (KeyError, ValueError, TypeError, OSError, IndexError):
                    continue
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, AttributeError):
        pass
    return False


class Readiness:
    def __init__(self):
        self.since = None

    def ready(self, items, event, pid):
        if (
            not {"Mute microphone", "Stop voice chat"}.issubset(items)
            or "Starting voice chat" in items
        ):
            self.since = None
            return False
        if event:
            return True
        # Some desktop builds omit the log. Never infer a call from mic use alone.
        if self.since is None:
            self.since = now()
        return now() - self.since >= 1 and recording(pid)
