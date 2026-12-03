#!/usr/bin/env bash
# Remove the Hotkey tools and their managed startup/configuration.
# PURGE=1 also removes the installed script directory.

set -u

DEST="${DEST:-$HOME/Documents/SCRIPT}"
PURGE="${PURGE:-0}"
SUDO="${SUDO:-}"
[[ -z "$SUDO" && "$(id -u)" -ne 0 ]] && SUDO="sudo"
BINDINGS="$HOME/.config/hypr/bindings.lua"
INPUT_CONFIG="$HOME/.config/hypr/input.lua"

printf '1/4 Stopping hotkey tools\n'
if systemctl --user is-enabled --quiet hotkey-tools.service; then
  systemctl --user disable --now hotkey-tools.service || true
fi
[[ -x "$DEST/stop_all.sh" ]] && "$DEST/stop_all.sh" || true

printf '2/4 Removing managed Hyprland bindings\n'
if [[ -f "$BINDINGS" ]]; then
  tmp="$(mktemp)"
  awk '
    /^-- >>> hotkey-tools/ { skip = 1; next }
    /^-- <<< hotkey-tools/ { skip = 0; next }
    /^-- >>> super-section-ctrl-alt-tab/ { skip = 1; next }
    /^-- <<< super-section-ctrl-alt-tab/ { skip = 0; next }
    !skip { print }
  ' "$BINDINGS" > "$tmp"
  mv "$tmp" "$BINDINGS"
fi
if [[ -f "$INPUT_CONFIG" ]] && grep -qF -- '-- >>> hotkey-tools-mouse-acceleration' "$INPUT_CONFIG"; then
  tmp="$(mktemp)"
  awk '
    /^-- >>> hotkey-tools-mouse-acceleration/ { skip = 1; next }
    /^-- <<< hotkey-tools-mouse-acceleration/ { skip = 0; next }
    !skip { print }
  ' "$INPUT_CONFIG" > "$tmp"
  mv "$tmp" "$INPUT_CONFIG"
fi
if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi

printf '3/4 Removing the user service and device permission rules\n'
rm -f "$HOME/.config/systemd/user/hotkey-tools.service"
systemctl --user daemon-reload 2>/dev/null || true
if [[ -n "$SUDO" ]]; then
  $SUDO rm -f /etc/udev/rules.d/99-uinput.rules /etc/tmpfiles.d/99-uinput.conf || true
  $SUDO udevadm control --reload-rules 2>/dev/null || true
else
  rm -f /etc/udev/rules.d/99-uinput.rules /etc/tmpfiles.d/99-uinput.conf
  udevadm control --reload-rules 2>/dev/null || true
fi
rm -f /tmp/hotkey-tools.log /tmp/hover_volume.log /tmp/dpiswitch.log

if [[ "$PURGE" == "1" ]]; then
  rm -rf "$DEST"
  printf '4/4 Removed scripts: %s\n' "$DEST"
else
  printf '4/4 Scripts kept at: %s\n' "$DEST"
fi

cat <<EOF

The input group membership and installed Python packages were left in place.
Remove group membership manually if desired: $SUDO gpasswd -d "$USER" input
EOF
