#!/usr/bin/env bash
#
# create-gnome-light-dark-wallpaper.sh — build a GNOME light/dark wallpaper combo.
#
# Looks in the current directory for:
#   BASE_light.EXT
#   BASE_dark.EXT
# and creates BASE.xml using GNOME's wallpaper-list format:
#   <filename>      -> light variant
#   <filename-dark> -> dark variant
#
# Usage:
#   ./create-gnome-light-dark-wallpaper.sh BASE_NAME
#
# Example:
#   ./create-gnome-light-dark-wallpaper.sh celestial
#   # expects celestial_light.jxl and celestial_dark.jxl
#
# Optional environment variables:
#   WALLPAPER_NAME        display name shown in Settings (default: prettified base)
#   WALLPAPER_OPTIONS     picture options (default: zoom)
#   WALLPAPER_SHADE_TYPE  shade type (default: solid)
#   WALLPAPER_PCOLOR      primary color (default: #000000)
#   WALLPAPER_SCOLOR      secondary color (default: #ffffff)
#
set -euo pipefail

readonly SYSTEM_XML_DIR='/usr/share/gnome-background-properties'
readonly SYSTEM_IMAGE_ROOT='/usr/share/backgrounds/local-wallpapers'
readonly USER_XML_DIR="${HOME}/.local/share/gnome-background-properties"
readonly USER_IMAGE_ROOT="${HOME}/.local/share/backgrounds/local-wallpapers"

usage() {
  cat <<'EOF'
Usage: create-gnome-light-dark-wallpaper.sh BASE_NAME

Looks for BASE_NAME_light.EXT and BASE_NAME_dark.EXT in the current directory,
then creates BASE_NAME.xml for GNOME Settings.

Options:
  -h, --help    show this help

Install targets are chosen interactively after the XML is created.
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

[[ $# -eq 1 ]] || { usage >&2; die 'Exactly one base name is required.'; }
base=$1

[[ $base =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || \
  die "Invalid base name '${base}'. Use only letters, digits, '_', '.' and '-', starting with a letter or digit."

for tool in file python3 install cp mkdir mktemp date; do
  command -v "$tool" >/dev/null || die "$tool is required."
done

# ---------------------------------------------------------------------------
# Find and validate the two source images.
# ---------------------------------------------------------------------------
shopt -s nullglob
light_candidates=("${base}"_light.*)
dark_candidates=("${base}"_dark.*)
shopt -u nullglob

((${#light_candidates[@]} == 1)) || \
  die "Expected exactly one '${base}_light.*' file in $(pwd); found ${#light_candidates[@]}."
((${#dark_candidates[@]} == 1)) || \
  die "Expected exactly one '${base}_dark.*' file in $(pwd); found ${#dark_candidates[@]}."

light_file=${light_candidates[0]}
dark_file=${dark_candidates[0]}

[[ -f $light_file && -r $light_file ]] || die "Not a readable file: $light_file"
[[ -f $dark_file && -r $dark_file ]] || die "Not a readable file: $dark_file"

light_ext=${light_file##*.}
dark_ext=${dark_file##*.}
[[ -n $light_ext && $light_ext != "$light_file" ]] || die "Cannot determine extension for: $light_file"
[[ -n $dark_ext && $dark_ext != "$dark_file" ]] || die "Cannot determine extension for: $dark_file"
[[ $light_ext == "$dark_ext" ]] || \
  die "Both images must use the same extension (found .${light_ext} and .${dark_ext})."

for image in "$light_file" "$dark_file"; do
  mime=$(file --mime-type -b -- "$image")
  [[ $mime == image/* ]] || die "Not an image: $image (MIME type: $mime)"
done

printf 'Light image: %s (%s)\n' "$light_file" "$(file --mime-type -b -- "$light_file")"
printf 'Dark image:  %s (%s)\n' "$dark_file" "$(file --mime-type -b -- "$dark_file")"

abs_path() {
  python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).resolve())' "$1"
}

light_abs=$(abs_path "$light_file")
dark_abs=$(abs_path "$dark_file")

# ---------------------------------------------------------------------------
# XML metadata.
# ---------------------------------------------------------------------------
display_name=${WALLPAPER_NAME:-}
if [[ -z $display_name ]]; then
  display_name=$(python3 - "$base" <<'PY'
import re
import sys

base = sys.argv[1]
print(re.sub(r'[_-]+', ' ', base).strip().title() or base)
PY
  )
fi

picture_options=${WALLPAPER_OPTIONS:-zoom}
shade_type=${WALLPAPER_SHADE_TYPE:-solid}
pcolor=${WALLPAPER_PCOLOR:-#000000}
scolor=${WALLPAPER_SCOLOR:-#ffffff}

write_xml() {
  local output=$1 light_path=$2 dark_path=$3
  python3 - "$output" "$light_path" "$dark_path" \
    "$display_name" "$picture_options" "$shade_type" "$pcolor" "$scolor" <<'PY'
import sys
from pathlib import Path
from xml.sax.saxutils import escape

output, light, dark, name, options, shade, pcolor, scolor = sys.argv[1:9]
xml = f'''<?xml version="1.0"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>{escape(name)}</name>
    <filename>{escape(light)}</filename>
    <filename-dark>{escape(dark)}</filename-dark>
    <options>{escape(options)}</options>
    <shade_type>{escape(shade)}</shade_type>
    <pcolor>{escape(pcolor)}</pcolor>
    <scolor>{escape(scolor)}</scolor>
  </wallpaper>
</wallpapers>
'''
Path(output).write_text(xml, encoding='utf-8')
PY
}

backup_file() {
  local target=$1 use_sudo=${2:-no}
  [[ -e $target ]] || return 0
  local backup="${target}.bak.$(date +%Y%m%d%H%M%S)-$$"
  if [[ $use_sudo == yes ]]; then
    sudo cp -p -- "$target" "$backup"
  else
    cp -p -- "$target" "$backup"
  fi
  printf 'Backed up: %s -> %s\n' "$target" "$backup"
}

# ---------------------------------------------------------------------------
# Create the local combo XML.
# ---------------------------------------------------------------------------
local_xml="${base}.xml"
if [[ -e $local_xml ]]; then
  overwrite=n
  read -r -p "Overwrite existing ${local_xml}? [y/N] " overwrite || true
  [[ $overwrite =~ ^[Yy]$ ]] || die 'Aborted; existing XML was left unchanged.'
  backup_file "$local_xml"
fi

write_xml "$local_xml" "$light_abs" "$dark_abs"
printf 'Created: %s\n' "$local_xml"

# ---------------------------------------------------------------------------
# Optional install.
# ---------------------------------------------------------------------------
printf '\nWhere should the combo be installed?\n'
printf '  1) User wallpaper list   (%s)\n' "$USER_XML_DIR"
printf '  2) System wallpaper list (%s)\n' "$SYSTEM_XML_DIR"
printf '  3) Nowhere               (leave %s here)\n' "$local_xml"

choice=3
read -r -p 'Choice [3]: ' choice || true
choice=${choice:-3}

case "$choice" in
  3)
    printf '\nDone. Select "%s" in Settings -> Appearance -> Background.\n' "$display_name"
    exit 0
    ;;
  1|2) ;;
  *) die "Invalid choice: $choice" ;;
esac

install_dirs() {
  local img_dir=$1 xml_dir=$2 use_sudo=$3
  if [[ $use_sudo == yes ]]; then
    sudo install -d -m 755 -- "$img_dir" "$xml_dir"
  else
    install -d -m 755 -- "$img_dir" "$xml_dir"
  fi
}

install_file() {
  local src=$1 dest=$2 use_sudo=$3
  if [[ $use_sudo == yes ]]; then
    sudo install -m 644 -- "$src" "$dest"
  else
    install -m 644 -- "$src" "$dest"
  fi
}

if [[ $choice == 1 ]]; then
  xml_dir=$USER_XML_DIR
  img_dir="${USER_IMAGE_ROOT}/${base}"
  use_sudo=no
else
  command -v sudo >/dev/null || die 'sudo is required for a system-wide install.'
  sudo -v
  xml_dir=$SYSTEM_XML_DIR
  img_dir="${SYSTEM_IMAGE_ROOT}/${base}"
  use_sudo=yes
fi

installed_light="${img_dir}/${base}_light.${light_ext}"
installed_dark="${img_dir}/${base}_dark.${dark_ext}"
installed_xml="${xml_dir}/${local_xml}"

install_dirs "$img_dir" "$xml_dir" "$use_sudo"
install_file "$light_file" "$installed_light" "$use_sudo"
install_file "$dark_file" "$installed_dark" "$use_sudo"
backup_file "$installed_xml" "$use_sudo"

tmp_xml=$(mktemp)
trap 'rm -f -- "$tmp_xml"' EXIT
write_xml "$tmp_xml" "$installed_light" "$installed_dark"
install_file "$tmp_xml" "$installed_xml" "$use_sudo"

printf '\nInstalled combo: %s\n' "$installed_xml"
printf 'Installed images: %s, %s\n' "$installed_light" "$installed_dark"
printf 'Select "%s" in Settings -> Appearance -> Background.\n' "$display_name"
printf 'If it does not appear immediately, close and reopen Settings.\n'
