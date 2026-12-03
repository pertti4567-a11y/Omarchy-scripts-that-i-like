#!/usr/bin/env python3
"""SUPER + J: toggle the split of the window under the cursor, then put it on
the cursor's side of the new split.

Hyprland 0.56 requires dispatchers via `hyprctl eval`; plain
`hyprctl dispatch layoutmsg togglesplit` is a parse error.
"""

import json
import subprocess
import sys
import time


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return ""


def jcmd(*args):
    try:
        return json.loads(run(["hyprctl", "-j", *args]) or "null")
    except Exception:
        return None


def dispatch_focus(address):
    run(["hyprctl", "eval", f'hl.dispatch(hl.dsp.focus({{ window = "address:{address}" }}))'])


def layout_msg(name):
    run(["hyprctl", "eval", f'hl.dispatch(hl.dsp.layout("{name}"))'])


def box(client):
    x, y = client["at"]
    w, h = client["size"]
    return x, y, w, h


def union(a, b):
    x = min(a[0], b[0])
    y = min(a[1], b[1])
    return x, y, max(a[0] + a[2], b[0] + b[2]) - x, max(a[1] + a[3], b[1] + b[3]) - y


def tiled(client):
    return bool(client.get("mapped") and client.get("visible") and not client.get("hidden") and not client.get("floating"))


def main():
    cursor = jcmd("cursorpos")
    if not cursor:
        return 0
    cx, cy = float(cursor["x"]), float(cursor["y"])

    clients = jcmd("clients") or []
    active_ws = jcmd("activeworkspace") or {}
    ws_id = active_ws.get("id")
    monitor_id = active_ws.get("monitorID")

    # Topmost tiled window under the pointer (hyprctl lists bottom-to-top).
    # `visible` is true for windows on inactive workspaces too, so filter by
    # the active workspace/monitor or a hover can jump to another desktop.
    hovered = None
    for client in clients:
        if not tiled(client):
            continue
        if (client.get("workspace") or {}).get("id") != ws_id or client.get("monitor") != monitor_id:
            continue
        x, y, w, h = box(client)
        if x <= cx < x + w and y <= cy < y + h:
            hovered = client

    # Fall back to the focused window when the pointer is over a gap/bar.
    if hovered is None:
        active = jcmd("activewindow") or {}
        hovered = next((c for c in clients if c.get("address") == active.get("address")), None)
    if hovered is None:
        return 0

    address = hovered["address"]
    dispatch_focus(address)
    time.sleep(0.08)

    clients = jcmd("clients") or []
    current = next((c for c in clients if c.get("address") == address), None)
    if current is None:
        return 0

    workspace = (current.get("workspace") or {}).get("id")
    monitor = current.get("monitor")
    a = box(current)

    # Find the sibling in this dwindle node: adjacent, same workspace/monitor,
    # and together with the active window forming a single rectangle.
    sibling = None
    best_area = None
    for client in clients:
        if client.get("address") == address or not tiled(client):
            continue
        if (client.get("workspace") or {}).get("id") != workspace or client.get("monitor") != monitor:
            continue
        b = box(client)
        ux, uy, uw, uh = union(a, b)
        if uw * uh > (a[2] * a[3] + b[2] * b[3]) * 1.3:
            continue
        adjacent = (
            abs(a[0] + a[2] - b[0]) < 30 or abs(b[0] + b[2] - a[0]) < 30
            or abs(a[1] + a[3] - b[1]) < 30 or abs(b[1] + b[3] - a[1]) < 30
        )
        if not adjacent:
            continue
        if best_area is None or uw * uh < best_area:
            best_area, sibling = uw * uh, client

    if sibling is None:
        layout_msg("togglesplit")
        return 0

    b = box(sibling)
    ux, uy, uw, uh = union(a, b)
    stacked = abs(a[0] - b[0]) < max(a[2], b[2]) * 0.2
    first = (a[1] < b[1]) if stacked else (a[0] < b[0])

    # `rotatesplit` flips the orientation and, when needed, swaps the two
    # halves in a single layout pass. Doing togglesplit + swapsplit instead
    # animates two separate flips.
    if stacked:  # final split will be left/right
        want_right = cx >= ux + uw / 2
        angle = 90 if want_right == first else 270
    else:  # final split will be top/bottom
        want_bottom = cy >= uy + uh / 2
        angle = 270 if want_bottom == first else 90

    layout_msg(f"rotatesplit {angle}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
