"""Use the desktop composer's model picker. ChatGPT owns the available choices."""

import subprocess
import time

POWER_LEVELS = ("Light", "Medium", "High", "Extra High", "Max")


def power_label(items):
    picker = items.get("model picker")
    return picker.get_name().partition("\xa0")[2].strip() if picker else ""


def model_label(name):
    return name.partition("\xa0")[0].strip()


def picker_name(name):
    return name.startswith(("GPT-", "Default ", "Auto ")) or name in ("Default", "Auto")


class Models:
    def __init__(self, controls, press):
        self.controls = controls
        self.press = press
        self.selected = ""
        self.options = []
        self.power = ""

    def current(self, items):
        if "model picker" in items:
            self.power = power_label(items)
            self.selected = model_label(items["model picker"].get_name())

    def wait(self, predicate, message="ChatGPT didn’t confirm the model. Try again."):
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline:
            items = self.controls()
            if predicate(items):
                return items
            time.sleep(0.06)
        raise ValueError(message)

    def menu(self):
        items = self.wait(lambda c: "model picker" in c)
        self.current(items)
        if "model menu" not in items:
            self.press(items["model picker"])
        items = self.wait(lambda c: "Select model" in c or c.get("models"))
        if not items.get("models"):
            self.press(items["Select model"])
            items = self.wait(lambda c: c.get("models"))
        rows = items["models"]
        self.options = [
            {"name": name, "enabled": enabled and sum(r[0] == name for r in rows) == 1}
            for name, _, enabled, _ in rows
        ]
        checked = [name for name, _, _, selected in rows if selected]
        if len(checked) == 1:
            self.selected = checked[0]
        return rows

    def close(self):
        items = self.controls()
        if "model menu" in items and "model picker" in items:
            self.press(items["model picker"])
            self.wait(lambda c: "model picker" in c and "model menu" not in c)

    def choose(self, name=None):
        try:
            rows = self.menu()
            if name is None:
                return
            matches = [row for row in rows if row[0] == name]
            if len(matches) != 1 or not matches[0][2]:
                raise ValueError("That model is unavailable. Choose another model.")
            if matches[0][3]:
                return
            self.press(matches[0][1])
            self.wait(lambda c: "model picker" in c and not c.get("models"))
            # Read back the checked radio item. The composer can display an
            # automatic model or an effort suffix instead of the menu label.
            confirmed = self.menu()
            if [n for n, _, _, checked in confirmed if checked] != [name]:
                raise ValueError("ChatGPT didn’t switch models. Choose another model.")
        finally:
            self.close()

    def set_power(self, target):
        if target not in POWER_LEVELS:
            raise ValueError("Unknown power level.")
        error = "ChatGPT didn’t confirm this power level."
        try:
            items = self.wait(lambda c: "model picker" in c, error)
            picker = items["model picker"]
            model = model_label(picker.get_name())
            if power_label(items) != target:
                if "model menu" not in items:
                    self.press(picker)
                self.adjust_power(model, target, error)
        finally:
            self.close()
            self.power = power_label(self.controls())
        if self.power != target:
            raise ValueError(error)

    def adjust_power(self, model, target, error):
        items = self.wait(
            lambda c: "power control" in c, "Power unavailable for this model."
        )
        # Move only inside the private desktop menu. Read back each step
        # because models can skip levels and Electron updates asynchronously.
        initial = power_label(items)
        if initial not in POWER_LEVELS:
            raise ValueError(error)
        index = POWER_LEVELS.index(target)
        direction = 1 if index > POWER_LEVELS.index(initial) else -1
        for _ in range(len(POWER_LEVELS)):
            before = power_label(items)
            if (
                before not in POWER_LEVELS
                or model_label(items["model picker"].get_name()) != model
            ):
                raise ValueError(error)
            if before == target:
                return
            if (index - POWER_LEVELS.index(before)) * direction < 0:
                raise ValueError("This model skips that power level.")
            subprocess.run(
                ["xdotool", "key", "Right" if direction > 0 else "Left"],
                check=True,
                timeout=1,
            )
            items = self.wait(
                lambda c, previous=before: (
                    "power control" in c
                    and power_label(c) in POWER_LEVELS
                    and power_label(c) != previous
                ),
                error,
            )
