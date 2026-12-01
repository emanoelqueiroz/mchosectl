#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Per-user installation (alternative to the PKGBUILD).
#   ./install.sh              install or update
#   ./install.sh --uninstall  remove everything
# On Arch / CachyOS the package is recommended instead:  cd pkg && makepkg -si
set -euo pipefail
cd "$(dirname "$0")"

ID=com.github.mchosectl
RULE=/etc/udev/rules.d/70-mchosectl.rules

# Names used by earlier versions of this project (mchose-battery).
LEGACY_IDS=(org.kde.plasma.mchosebattery com.github.mchosebattery)
LEGACY_BIN="$HOME/.local/bin/mchose-battery"
LEGACY_RULE=/etc/udev/rules.d/70-mchose-headset.rules

remove_legacy() {
    local id
    for id in "${LEGACY_IDS[@]}"; do
        kpackagetool6 -t Plasma/Applet -r "$id" &>/dev/null || true
    done
    rm -f "$LEGACY_BIN"
    if [[ -e "$LEGACY_RULE" ]]; then
        sudo rm -f "$LEGACY_RULE"
    fi
}

ICON_DIR="$HOME/.local/share/icons/hicolor/scalable/apps"

if [[ "${1:-}" == "--uninstall" ]]; then
    rm -f "$HOME/.local/bin/mchosectl" "$ICON_DIR/mchosectl.svg" "$ICON_DIR/mchosectl-symbolic.svg"
    kpackagetool6 -t Plasma/Applet -r "$ID" &>/dev/null || true
    sudo rm -f "$RULE"
    remove_legacy
    sudo udevadm control --reload-rules
    echo "Removed. Restart Plasma: systemctl --user restart plasma-plasmashell"
    exit 0
fi

for pkg in mchosectl mchose-headset-battery; do
    if pacman -Qq "$pkg" &>/dev/null; then
        echo "The '$pkg' package is installed with pacman; remove it first (sudo pacman -R $pkg)" \
             "or keep using the package instead of this script." >&2
        exit 1
    fi
done
command -v python3 >/dev/null || { echo "Python is required: sudo pacman -S python" >&2; exit 1; }
command -v kpackagetool6 >/dev/null || { echo "kpackagetool6 not found (is Plasma 6 installed?)" >&2; exit 1; }

echo "==> Removing files from earlier versions (if any)"
remove_legacy

echo "==> Backend: ~/.local/bin/mchosectl"
install -Dm755 mchosectl "$HOME/.local/bin/mchosectl"

echo "==> Icons: ~/.local/share/icons/hicolor/scalable/apps/"
install -Dm644 icons/mchosectl.svg icons/mchosectl-symbolic.svg -t "$ICON_DIR/"

echo "==> udev rule (asks for your sudo password)"
sudo install -Dm644 70-mchosectl.rules "$RULE"
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=hidraw

echo "==> Plasma widget"
# -u (upgrade) fails when the widget is not installed yet; then install with -i
kpackagetool6 -t Plasma/Applet -u "plasmoid/$ID" &>/dev/null \
    || kpackagetool6 -t Plasma/Applet -i "plasmoid/$ID"

cat <<'EOF'

Done. Try it:  ~/.local/bin/mchosectl
To show the widget in the system tray: right-click the tray arrow ->
"Configure System Tray" -> Entries -> "MCHOSE Headset" -> Always shown.
If Plasma was already running:  systemctl --user restart plasma-plasmashell
EOF
