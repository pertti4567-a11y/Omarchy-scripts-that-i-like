#!/usr/bin/env python3
"""Make Super+§ perform Hyprland's Ctrl+Alt+Tab action."""
import subprocess
import sys

result = subprocess.run(
    ["hyprctl", "dispatch", 'hl.dsp.focus({ monitor = "+1" })'],
    check=False,
)
sys.exit(result.returncode)
