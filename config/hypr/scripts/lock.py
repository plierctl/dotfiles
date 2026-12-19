"""Size Hyprlock's integer font settings once per output at lock time."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

CONFIG = Path.home() / ".config/hypr/hyprlock.conf"


def output_scale(output):
    # Hyprlock draws on the output's pixel buffer, including fractional scales.
    width, height = output["width"], output["height"]
    if output.get("transform", 0) in (1, 3, 5, 7):
        width, height = height, width
    if min(width, height) <= 0:
        raise ValueError("Invalid display size")
    # Limit the clock width on portrait displays.
    return min(height / 1440, width / 900)


def render(template, outputs):
    scales = {}
    for output in outputs:
        if output.get("disabled"):
            continue
        name = output["name"]
        if not re.fullmatch(r"[A-Za-z0-9_.:-]+", name):
            raise ValueError("Invalid output name")
        scales[name] = output_scale(output)
    if not scales:
        raise ValueError("No active outputs")

    def label(match):
        block = match[0]
        if not re.search(r"(?m)^    monitor = *$", block):
            return block
        copies = []
        for name, scale in scales.items():
            copy = re.sub(r"(?m)^    monitor = *$", f"    monitor = {name}", block)
            copy = re.sub(r"(?m)^    font_size = (\d+)",
                          lambda m: f"    font_size = {max(9, round(int(m[1]) * scale))}", copy)
            copies.append(copy)
        return "\n\n".join(copies)

    # Keep the background and password field global, including on hot-plug.
    return re.sub(r"(?ms)^label \{\n.*?^\}", label, template)


def main():
    try:
        outputs = subprocess.check_output(["hyprctl", "-j", "monitors"], timeout=0.5)
        config = render(CONFIG.read_text(encoding="utf-8"), json.loads(outputs))
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", suffix=".conf",
                                         dir=os.environ.get("XDG_RUNTIME_DIR")) as tmp:
            tmp.write(config)
            tmp.flush()
            return subprocess.call(["hyprlock", "--config", tmp.name])
    except (OSError, subprocess.SubprocessError, KeyError, ValueError, TypeError) as exc:
        print(f"Cannot size Hyprlock ({type(exc).__name__}). Using default layout.", file=sys.stderr)
        return 1  # Both launch commands fall back to plain hyprlock on failure.


if __name__ == "__main__":
    sys.exit(main())
