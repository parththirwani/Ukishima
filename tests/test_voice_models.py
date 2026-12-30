"""Exercise the two-level desktop model menu without making a call."""

import unittest
from unittest.mock import Mock

from scripts.voice_models import Models, model_label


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
