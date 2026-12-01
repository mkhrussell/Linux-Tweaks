#!/usr/bin/env bash
# Run the extension in a throwaway headless GNOME Shell.
#
# This is a development smoke test. It installs the extension into a temporary
# XDG home and does not touch the real user installation.

set -euo pipefail

UUID="search-on-pointer@mkhrussell"
TEST_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(cd -- "${TEST_DIR}/.." && pwd)"

command -v gnome-shell-test-tool >/dev/null 2>&1 \
    || { printf 'error: gnome-shell-test-tool not found\n' >&2; exit 1; }

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

gnome-extensions pack --force --out-dir "$TMP_DIR" "$SRC_DIR" >/dev/null

exec dbus-run-session -- gnome-shell-test-tool \
    --headless \
    --disable-animations \
    --extension "$TMP_DIR/${UUID}.shell-extension.zip" \
    "$TEST_DIR/search-on-pointer-test.js"
