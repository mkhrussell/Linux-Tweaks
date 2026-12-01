#!/usr/bin/env bash
# Install, uninstall, or inspect the Search on Pointer GNOME Shell extension.
#
# The extension is installed for the current user only. It does not touch
# system files and it does not restart GNOME Shell.

set -euo pipefail

UUID="search-on-pointer@mkhrussell"
SCHEMA="org.gnome.shell.extensions.search-on-pointer"
KEYBINDING="toggle-search"

SRC_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
EXT_DIR="${DATA_HOME}/gnome-shell/extensions/${UUID}"
TMP_DIR=""

cleanup() {
    if [[ -n "${TMP_DIR:-}" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

get_enabled_extensions() {
    gsettings get org.gnome.shell enabled-extensions 2>/dev/null || printf '@as []\n'
}

set_enabled_extensions() {
    gsettings set org.gnome.shell enabled-extensions "$1"
}

add_to_enabled_extensions() {
    require python3

    local current updated
    current="$(get_enabled_extensions)"
    updated="$(python3 - "$UUID" "$current" <<'PY'
import ast
import sys

uuid, current = sys.argv[1], sys.argv[2]
try:
    values = list(ast.literal_eval(current))
except (SyntaxError, ValueError):
    values = []

if uuid not in values:
    values.append(uuid)

print(repr(values))
PY
)"
    set_enabled_extensions "$updated"
}

remove_from_enabled_extensions() {
    require python3

    local current updated
    current="$(get_enabled_extensions)"
    updated="$(python3 - "$UUID" "$current" <<'PY'
import ast
import sys

uuid, current = sys.argv[1], sys.argv[2]
try:
    values = [value for value in ast.literal_eval(current) if value != uuid]
except (SyntaxError, ValueError):
    values = []

print(repr(values))
PY
)"
    set_enabled_extensions "$updated"
}

installed() {
    [[ -f "${EXT_DIR}/metadata.json" ]]
}

show_status() {
    printf 'Extension: %s\n' "$UUID"
    printf 'Install path: %s\n' "$EXT_DIR"

    if installed; then
        printf 'Installed: yes\n'
        gnome-extensions info "$UUID" 2>/dev/null | sed 's/^/  /' || true
    else
        printf 'Installed: no\n'
    fi

    printf 'Shortcut setting:\n'
    gsettings --schemadir "${EXT_DIR}/schemas" get "$SCHEMA" "$KEYBINDING" 2>/dev/null \
        | sed 's/^/  /' \
        || printf '  (schema not available)\n'

    local window_menu
    window_menu="$(gsettings get org.gnome.desktop.wm.keybindings activate-window-menu 2>/dev/null || true)"
    if [[ -n "$window_menu" && "$window_menu" != "@as []" && "$window_menu" != "[]" ]]; then
        printf 'Note: GNOME uses %s for the window menu (activate-window-menu).\n' "$window_menu"
        printf '      If your search shortcut uses the same keys and does not work, free it with:\n'
        printf '      gsettings set org.gnome.desktop.wm.keybindings activate-window-menu "[]"\n'
    fi
}

install_extension() {
    require gnome-extensions
    require glib-compile-schemas

    TMP_DIR="$(mktemp -d)"

    gnome-extensions pack --force --out-dir "$TMP_DIR" "$SRC_DIR" >/dev/null

    printf 'Installing to %s\n' "$EXT_DIR"
    gnome-extensions install --force "${TMP_DIR}/${UUID}.shell-extension.zip"

    if gnome-extensions enable "$UUID" 2>/dev/null; then
        printf '\nEnabled. Press Alt+Space (or your configured shortcut) to search.\n'
    else
        add_to_enabled_extensions
        printf '\nInstalled and enabled for the next login.\n'
        printf 'GNOME Shell only loads newly installed extensions at startup.\n'
        printf 'Log out and back in, then press Alt+Space.\n'
    fi
}

uninstall_extension() {
    require gnome-extensions

    gnome-extensions disable "$UUID" 2>/dev/null || true
    remove_from_enabled_extensions

    if installed; then
        rm -rf "$EXT_DIR"
        printf 'Removed %s\n' "$EXT_DIR"
    else
        printf 'Extension is not installed.\n'
    fi

    printf 'Log out and back in to unload it from the running shell.\n'
}

case "${1:-}" in
    --check)
        show_status
        ;;
    --uninstall|--remove)
        uninstall_extension
        ;;
    --help|-h)
        printf 'Usage: %s [--check|--uninstall]\n' "${0##*/}"
        printf '\n'
        printf '  (no option)   install and enable the extension\n'
        printf '  --check       show installation, shortcut, and conflict status\n'
        printf '  --uninstall   remove the extension\n'
        ;;
    "")
        install_extension
        ;;
    *)
        die "unknown option: $1 (try --help)"
        ;;
esac
