"""Exercise the two-level desktop model menu without making a call."""

import unittest
from unittest.mock import Mock, patch

from scripts.voice_models import POWER_LEVELS, Models, model_label


class ModelTests(unittest.TestCase):
    def setUp(self):
        self.picker = Mock()
        self.picker.get_name.return_value = "GPT-A \xa0 Max"
        self.active = "GPT-A"
        self.page = "closed"
        self.options = [
            ("GPT-A", True),
            ("GPT-B", True),
            ("GPT-C", False),
            ("Default", True),
        ]
        self.ignore = False
        self.models = Models(self.controls, self.press)

    def controls(self):
        data = {"model picker": self.picker}
        if self.page != "closed":
            data["model menu"] = True
            if self.page == "main":
                data["Select model"] = "open"
                data["power control"] = True
            else:
                data["models"] = [
                    (name, name, enabled, name == self.active)
                    for name, enabled in self.options
                ]
        return data

    def press(self, button):
        if button is self.picker:
            self.page = "main" if self.page == "closed" else "closed"
        elif button == "open":
            self.page = "options"
        else:
            self.page = "closed"
            if not self.ignore:
                self.active = button

    def test_read_and_switch(self):
        self.assertEqual(model_label("GPT-A \xa0 Max"), "GPT-A")
        self.models.choose()
        self.assertEqual(self.models.selected, "GPT-A")
        self.assertEqual(len(self.models.options), 4)
        self.models.choose("GPT-B")
        self.assertEqual(self.active, "GPT-B")
        self.assertEqual(self.models.selected, "GPT-B")
        self.assertEqual(self.page, "closed")

    def test_checked_default_overrides_button(self):
        self.models.choose("Default")
        self.assertEqual(self.models.selected, "Default")

    def test_unavailable_and_duplicate_names_are_rejected(self):
        self.options.append(("GPT-B", True))
        for name in ("GPT-B", "GPT-C", "missing"):
            with self.assertRaises(ValueError):
                self.models.choose(name)
            self.assertEqual(self.page, "closed")
            self.assertEqual(self.active, "GPT-A")

    def test_unconfirmed_choice_is_not_reported(self):
        self.ignore = True
        with self.assertRaises(ValueError):
            self.models.choose("GPT-B")
        self.assertEqual(self.models.selected, "GPT-A")
        self.assertEqual(self.page, "closed")

    def test_power_round_trip_and_no_op(self):
        self.index = 4

        def step(command, **kwargs):
            self.assertEqual(self.page, "main")
            self.index += 1 if command[-1] == "Right" else -1
            self.picker.get_name.return_value = "GPT-A \xa0 " + POWER_LEVELS[self.index]

        with patch("scripts.voice_models.subprocess.run", side_effect=step) as key:
            self.models.set_power("Max")
            key.assert_not_called()
            for level in ("Light", "Extra High", "Max"):
                self.models.set_power(level)
                self.assertEqual(self.models.power, level)
                self.assertEqual(self.page, "closed")
            self.assertEqual(key.call_count, 8)

    def test_invalid_power_never_sends_keys(self):
        with patch("scripts.voice_models.subprocess.run") as key:
            with self.assertRaises(ValueError):
                self.models.set_power("unknown")
            self.picker.get_name.return_value = "GPT-A"
            with self.assertRaises(ValueError):
                self.models.set_power("Light")
            key.assert_not_called()
            self.assertEqual(self.page, "closed")

    def test_power_failure_reads_back_actual_level(self):
        with (
            patch("scripts.voice_models.subprocess.run", side_effect=OSError),
            self.assertRaises(OSError),
        ):
            self.models.set_power("Light")
        self.assertEqual(self.models.power, "Max")
        self.assertEqual(self.page, "closed")
