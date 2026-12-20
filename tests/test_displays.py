"""Offline regression tests for monitor selection and lock screen sizing."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

HYPR = Path(__file__).resolve().parents[1] / "config/hypr"
sys.path.insert(0, str(HYPR / "scripts"))
import lock


class Displays(unittest.TestCase):
    def test_one_rule_for_every_connector(self):
        lua = (HYPR / "hyprland.lua").read_text()
        rules = re.findall(r"^hl\.monitor\((.*?)\)$", lua, re.M)
        self.assertEqual(len(rules), 1)
        for option in ('output = ""', 'mode = "preferred"', 'position = "auto"',
                       "vrr = 1", "scale = 1"):
            self.assertIn(option, rules[0])

    def test_per_display_fonts_and_global_field(self):
        displays = [
            ("HDMI-A-1", 1280, 720, 0, 120),
            ("eDP-1", 1920, 1080, 0, 180),
            ("DP-2", 2560, 1440, 0, 240),
            ("DP-3", 3840, 2160, 0, 360),
            ("DP-4", 1920, 1080, 1, 288),
        ]
        screens = [dict(name=n, width=w, height=h, transform=t)
                   for n, w, h, t, _ in displays]
        result = lock.render((HYPR / "hyprlock.conf").read_text(), screens)
        self.assertEqual(result.count("input-field {"), 1)
        self.assertEqual(result.count("background {"), 1)
        self.assertIn("input-field {\n    monitor =\n", result)
        self.assertIn("background {\n    monitor =\n", result)
        labels = re.findall(r"^label \{.*?^\}", result, re.M | re.S)
        for name, _, _, _, expected in displays:
            mine = [label for label in labels if f"monitor = {name}\n" in label]
            self.assertEqual(len(mine), 7)
            self.assertEqual(sum(f"font_size = {expected}\n" in label for label in mine), 2)
            self.assertTrue(any("weather.py" in label for label in mine))

    def test_lock_commands_and_fallback(self):
        cmd = (HYPR / "hypridle.conf").read_text().split("lock_cmd = ", 1)[1].splitlines()[0]
        # The keybind locks through hypridle, so lock_cmd is the only lock command.
        self.assertIn('run("loginctl lock-session")', (HYPR / "hyprland.lua").read_text())
        with TemporaryDirectory() as tmp:
            home = Path(tmp)
            (home / ".config").mkdir()
            (home / ".config/hypr").symlink_to(HYPR)
            for name, script in {
                "pidof": "exit 1",
                "hyprctl": 'printf "%s" "$MONITORS"',
                "hyprlock": 'if [ "$1" = "--config" ]; then cat "$2"; else echo plain; fi',
            }.items():
                tool = home / name
                tool.write_text("#!/bin/sh\n" + script + "\n")
                tool.chmod(0o755)

            def run(info):
                env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, MONITORS=info,
                           PATH=tmp + os.pathsep + os.environ["PATH"])
                return subprocess.run(["sh", "-c", cmd], env=env, capture_output=True,
                                      check=True, text=True, timeout=3).stdout

            output = run(json.dumps([dict(name="DP-5", width=1920, height=1080)]))
            self.assertIn("monitor = DP-5", output)
            self.assertIn("font_size = 180", output)
            for invalid in ("not json", "[]", '[{"name": "DP-1\\n}"}]'):
                self.assertEqual(run(invalid), "plain\n")
            self.assertFalse(list(home.glob("*.conf")))


if __name__ == "__main__":
    unittest.main()
