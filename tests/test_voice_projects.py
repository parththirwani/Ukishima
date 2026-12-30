"""Exercise the desktop picker contract without opening a mic or trusting a folder."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from scripts.voice_projects import Projects, current, project_name, store


class ProjectTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.picker = Mock()
        self.picker.get_name.return_value = "Change project: Work"
        self.menu_open = False
        self.entries = {
            "Work": ["Work"],
            "New folder": ["New folder"],
            "Duplicate": [1, 2],
        }
        self.projects = Projects(self.base, self.base, self.controls, self.press)
        for name, value in [
            ("time.sleep", None),
            ("folder_hints", {"Work": ["/tmp/work"]}),
        ]:
            mock = patch("scripts.voice_projects." + name, return_value=value)
            mock.start()
            self.addCleanup(mock.stop)

    def controls(self):
        items = {"project picker": self.picker}
        if self.menu_open:
            items.update({"no project": "outside", "options": self.entries})
        return items

    def press(self, node):
        if node is self.picker:
            self.menu_open = not self.menu_open
        else:
            self.menu_open = False
            self.picker.get_name.return_value = (
                "Choose project" if node == "outside" else "Change project: " + node
            )

    def test_no_project_and_persistence(self):
        self.projects.select()
        self.assertEqual(self.projects.selected, "Work")
        self.assertTrue(self.projects.ready())
        self.projects.select("")
        self.assertEqual(current(self.picker), "")
        self.press("Work")
        self.projects.select()
        self.assertEqual(current(self.picker), "")
        self.assertTrue(self.projects.valid)

    def test_missing_or_ambiguous_blocks_calls(self):
        self.projects.select("Work")
        for bad in ("Missing", "Duplicate"):
            self.projects.select(bad)
            self.assertFalse(self.projects.ready())
            self.assertEqual(
                json.loads(self.projects.preference.read_text()), {"name": "Work"}
            )
            self.assertFalse(self.menu_open)

    def test_request_and_path_hint(self):
        store(self.projects.request, ["select", "New folder"])
        self.assertTrue(self.projects.poll())
        state = json.loads(self.projects.state.read_text())
        self.assertEqual(state["selected"], "New folder")
        self.assertEqual(state["items"][1]["paths"], ["/tmp/work"])
        self.assertFalse(self.projects.poll())

    def test_workspace_badge_is_not_part_of_name(self):
        child = Mock()
        child.get_name.return_value = "Work"
        child.get_role_name.return_value = "static"
        from unittest.mock import MagicMock

        node = MagicMock()
        node.get_name.return_value = "Work Folder"
        node.__iter__.return_value = [child]
        self.assertEqual(project_name(node), "Work")

    def test_cancel_folder_picker(self):
        store(self.projects.request, ["cancel"])
        with self.assertRaisesRegex(ValueError, "cancelled"):
            self.projects.wait_for_folder()

    def test_trust_requires_explicit_matching_path(self):
        for reply in (["cancel"], ["trust", "/other"], ["trust", "/tmp/selected"]):
            with self.subTest(reply=reply):
                p = self.projects
                p.menu = Mock(return_value={"new project": "new"})
                p.controls = Mock(
                    return_value={
                        "Create project": "create",
                        "Trust folder": "trust",
                        "trust path": "/tmp/selected",
                    }
                )
                p.press = Mock()
                p.wait_for_folder = Mock(return_value="selected")
                p.wait = Mock(
                    side_effect=[
                        "add",
                        Mock(),
                        True,
                        {"Trust folder": "trust", "trust path": "/tmp/selected"},
                        self.picker,
                    ]
                )
                p.refresh = Mock()
                store(p.request, reply)
                with patch("scripts.voice_projects.subprocess.run"):
                    if reply == ["trust", "/tmp/selected"]:
                        p.add_folder()
                        p.press.assert_called_with("trust")
                        p.refresh.assert_called_once_with("selected")
                    else:
                        with self.assertRaises(ValueError):
                            p.add_folder()
                        p.press.assert_called_with("create")
