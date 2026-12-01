#!/usr/bin/env bash
# Run the extension in a throwaway headless GNOME Shell with two virtual
# monitors. This checks that the search popup follows the mouse pointer.

set -euo pipefail

UUID="search-on-pointer@mkhrussell"
TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(cd -- "${TEST_DIR}/.." && pwd)"

command -v gnome-shell >/dev/null 2>&1 \
    || { printf 'error: gnome-shell not found\n' >&2; exit 1; }

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "${TMP_DIR}/data/gnome-shell/extensions/${UUID}" \
    "${TMP_DIR}/config"

gnome-extensions pack --force --out-dir "$TMP_DIR" "$SRC_DIR" >/dev/null
unzip -q "${TMP_DIR}/${UUID}.shell-extension.zip" \
    -d "${TMP_DIR}/data/gnome-shell/extensions/${UUID}"
glib-compile-schemas \
    "${TMP_DIR}/data/gnome-shell/extensions/${UUID}/schemas"

export XDG_DATA_HOME="${TMP_DIR}/data"
export XDG_CONFIG_HOME="${TMP_DIR}/config"

dbus-run-session -- gsettings set org.gnome.shell enabled-extensions \
    "['${UUID}']"
dbus-run-session -- gsettings set org.gnome.desktop.interface \
    enable-animations false

exec dbus-run-session -- gnome-shell \
    --headless \
    --no-x11 \
    --wayland-display gnome-shell-search-multi-display \
    --virtual-monitor 1280x720 \
    --virtual-monitor 1280x720 \
    --automation-script "${TEST_DIR}/multi-monitor-test.js"
