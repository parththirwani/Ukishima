"""Exercise the daemon's command boundary without using the user's session."""

import json
import os
import runpy
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import Mock, patch

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
with patch.object(sys, "path", [str(SCRIPTS), *sys.path]):
    import voice_runtime as runtime


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        with (
            patch.dict(os.environ, XDG_RUNTIME_DIR=tmp.name),
            patch.object(sys, "path", [str(SCRIPTS), *sys.path]),
        ):
            self.voice = runpy.run_path(str(SCRIPTS / "chatgpt-voice"))
        self.cmd = self.voice["commands"]
        self.cmd.mark("warm")
        clock = patch.object(runtime, "now", return_value=100)
        self.clock = clock.start()
        self.addCleanup(clock.stop)

    def test_duplicate_start_and_stop_priority(self):
        self.assertTrue(self.cmd.send([]))
        self.assertEqual(self.cmd.take("0"), 100)
        self.clock.return_value += 1
        self.assertFalse(self.cmd.send([]))
        self.cmd.send(["--end"])
        self.assertFalse(self.cmd.send([]))
        self.assertTrue(self.cmd.stop.exists())
        self.assertIsNone(self.cmd.take("0"))

    def test_stale_or_wrong_action_never_resumes(self):
        self.cmd.mark("listening")
        self.assertFalse(self.cmd.send(["--keys", "2"]))
        self.cmd.send(["--keys", "1"])
        self.cmd.mark("standby")
        self.assertIsNone(self.cmd.take("2"))
        self.clock.return_value += 1
        self.cmd.send([])
        self.clock.return_value += 4
        self.assertIsNone(self.cmd.take("2"))
        self.cmd.mark("warm")
        self.cmd.send([])
        self.clock.return_value += 26
        self.assertIsNone(self.cmd.take("0"))

    def test_project_refresh_before_start_and_cancel(self):
        self.cmd.send(["--project", "refresh"])
        self.cmd.send([])
        self.assertIsNone(self.cmd.take("0"))
        self.cmd.project.unlink()
        self.assertEqual(self.cmd.take("0"), 100)
        self.cmd.mark("warm")
        self.clock.return_value += 1
        self.cmd.send([])
        self.cmd.send(["--end"])
        self.assertIsNone(self.cmd.take("0"))

    def test_retry_only_once_before_live(self):
        pending = self.voice["Startup"]()
        with patch.dict(pending.retry.__globals__, now=lambda: 100):
            self.assertFalse(pending.retry())
            pending.start = 70
            self.assertFalse(pending.retry())
            pending.start = 90
            self.assertTrue(pending.retry())
            self.assertFalse(pending.retry())
            pending.retried = False
            self.cmd.send(["--end"])
            self.assertFalse(pending.retry())

    def test_missing_event_requires_stable_controls_and_owned_stream(self):
        r = runtime.Readiness()
        active = {"Stop voice chat", "Mute microphone"}
        with patch.object(runtime, "recording", return_value=False) as mic:
            self.assertFalse(r.ready(active, False, 8))
            self.clock.return_value += 2
            self.assertFalse(r.ready(active, False, 8))
            mic.return_value = True
            self.assertFalse(r.ready(active | {"Starting voice chat"}, True, 8))
            self.assertFalse(r.ready(active, False, 8))
            self.clock.return_value += 2
            self.assertTrue(r.ready(active, False, 8))
            self.assertFalse(r.ready({"Mute microphone"}, True, 8))
            self.assertTrue(r.ready(active, True, 8))

    def test_other_process_or_corked_stream_is_not_proof(self):
        stream = {
            "properties": {"application.process.id": str(os.getpid())},
            "corked": False,
            "mute": False,
        }
        with patch.object(runtime.subprocess, "check_output") as read:
            read.return_value = json.dumps([stream])
            self.assertFalse(runtime.recording(-1))
            self.assertTrue(runtime.recording(os.getppid()))
            read.return_value = json.dumps([dict(stream, corked=True)])
            self.assertFalse(runtime.recording(os.getppid()))
            read.side_effect = FileNotFoundError
            self.assertFalse(runtime.recording(os.getppid()))

    def test_mute_is_idempotent_and_stop_blocks_resume(self):
        mute = self.voice["set_muted"]
        button = Mock()
        with patch.dict(
            mute.__globals__,
            app=Mock(poll=lambda: None),
            controls=lambda: {"Unmute microphone": button},
        ):
            mute(True)
            button.do_action.assert_not_called()
            self.cmd.send(["--end"])
            with self.assertRaises(self.voice["Finished"]):
                mute(False)
            button.do_action.assert_not_called()

    def test_concurrent_presses_have_one_consumer(self):
        with ThreadPoolExecutor(max_workers=8) as pool:
            sent = list(pool.map(self.cmd.send, [[]] * 24))
            claimed = list(pool.map(self.cmd.take, ["0"] * 24))
        self.assertEqual(sent.count(True), 1)
        self.assertEqual(claimed.count(100), 1)

    def test_folder_selection_blocks_start_but_allows_cancel(self):
        self.cmd.send(["--project", "browse"])
        self.assertFalse(self.cmd.send([]))
        self.cmd.send(["--project", "cancel"])
        self.assertEqual(json.loads(self.cmd.project.read_text()), ["cancel"])
        self.assertFalse(self.cmd.request.exists())

    def test_cancel_during_restart_cannot_press_voice(self):
        connect = self.voice["connect"]
        button = Mock()
        self.cmd.send(["--end"])
        with (
            patch.dict(
                connect.__globals__,
                wait_for=Mock(return_value=("Start new voice chat", button)),
            ),
            self.assertRaises(self.voice["Finished"]),
        ):
            connect(100)
        button.do_action.assert_not_called()

    def test_old_instance_event_cannot_signal_new_app(self):
        old, new = Mock(), Mock()
        track = self.voice["track"]
        with patch.dict(track.__globals__, connected=new):
            track(Mock(stdout=[b"realtime_session_started"]), old)
        old.set.assert_called_once()
        new.set.assert_not_called()

    def test_model_selection_and_call_are_mutually_exclusive(self):
        self.cmd.send(["--project", "model", "GPT-A"])
        self.assertFalse(self.cmd.send([]))
        self.cmd.send(["--project", "select", "other"])
        self.assertEqual(json.loads(self.cmd.project.read_text()), ["model", "GPT-A"])
        self.cmd.project.unlink()
        self.cmd.mark("loading")
        self.cmd.mark("warm")
        self.cmd.send([])
        self.cmd.send(["--project", "model", "GPT-B"])
        self.assertFalse(self.cmd.project.exists())
        self.cmd.take("0")
        for phase in ("connecting", "listening", "standby"):
            self.cmd.mark(phase)
            self.cmd.send(["--project", "model", "GPT-B"])
            self.assertFalse(self.cmd.project.exists())

    def test_power_changes_exclude_calls_and_model_changes(self):
        for phase in ("connecting", "listening", "standby"):
            self.cmd.mark(phase)
            self.cmd.send(["--project", "power", "Max"])
            self.assertFalse(self.cmd.project.exists())
        self.cmd.mark("warm")
        self.cmd.send(["--project", "power", "Light"])
        self.assertFalse(self.cmd.send([]))
        self.cmd.send(["--project", "model", "GPT-A"])
        self.assertEqual(json.loads(self.cmd.project.read_text()), ["power", "Light"])

    def test_hangup_returns_to_session_cleanup_instead_of_reusing_writer(self):
        call = self.voice["call"]
        pending = self.voice["Startup"]()
        pending.start = 100
        pending.project = "Work"
        projects = Mock(selected="Work")
        prepare = Mock()
        stop_button = Mock()
        with patch.dict(
            call.__globals__,
            Projects=Mock(return_value=projects),
            prepare=prepare,
            time=Mock(),
            check_app=Mock(),
            connect=Mock(),
            listening=lambda _: self.cmd.send(["--end"]),
            controls=Mock(
                side_effect=[
                    {"Stop voice chat": stop_button},
                    {"Start voice chat": True},
                ]
            ),
            mark=Mock(),
            notify=Mock(),
        ):
            call(pending)
        stop_button.do_action.assert_called_once_with(0)
        self.assertEqual(prepare.call_count, 2)
        self.assertIsNone(pending.start)
