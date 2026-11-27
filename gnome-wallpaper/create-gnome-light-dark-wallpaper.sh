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
# The destination is chosen interactively before the XML is written, so the XML
# always points at the images in their final location.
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

readonly SYSTEM_BACKGROUNDS_DIR='/usr/share/backgrounds'
readonly SYSTEM_XML_DIR='/usr/share/gnome-background-properties'
readonly USER_BACKGROUNDS_DIR="${HOME}/.local/share/backgrounds"
readonly USER_XML_DIR="${HOME}/.local/share/gnome-background-properties"

usage() {
  cat <<'EOF'
Usage: create-gnome-light-dark-wallpaper.sh BASE_NAME

Looks for BASE_NAME_light.EXT and BASE_NAME_dark.EXT in the current directory,
then asks where to place the images and XML. The generated XML points at the
final image paths.

Options:
  -h, --help    show this help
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

confirm_overwrite() {
  local target=$1
  [[ -e $target ]] || return 0
  local answer=n
  read -r -p "Overwrite existing ${target}? [y/N] " answer || true
  [[ $answer =~ ^[Yy]$ ]] || die "Aborted; ${target} was left unchanged."
}

install_dirs() {
  local use_sudo=$1
  shift
  if [[ $use_sudo == yes ]]; then
    sudo install -d -m 755 -- "$@"
  else
    install -d -m 755 -- "$@"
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

# ---------------------------------------------------------------------------
# Choose the final destination before writing any XML.
# ---------------------------------------------------------------------------
printf '\nWhere should the combo images be placed?\n'
printf '  1) System  images: %s | XML: %s\n' "$SYSTEM_BACKGROUNDS_DIR" "$SYSTEM_XML_DIR"
printf '  2) User    images: %s | XML: %s\n' "$USER_BACKGROUNDS_DIR" "$USER_XML_DIR"
printf '  3) None    images: current directory | XML: current directory\n'

choice=3
read -r -p 'Choice [3]: ' choice || true
choice=${choice:-3}

use_sudo=no
case "$choice" in
  1)
    command -v sudo >/dev/null || die 'sudo is required for a system-wide install.'
    sudo -v
    image_dir=$SYSTEM_BACKGROUNDS_DIR
    xml_dir=$SYSTEM_XML_DIR
    use_sudo=yes
    ;;
  2)
    image_dir=$USER_BACKGROUNDS_DIR
    xml_dir=$USER_XML_DIR
    ;;
  3)
    image_dir=$(dirname -- "$light_abs")
    xml_dir=$(dirname -- "$light_abs")
    ;;
  *) die "Invalid choice: $choice" ;;
esac

final_light="${image_dir}/${base}_light.${light_ext}"
final_dark="${image_dir}/${base}_dark.${dark_ext}"
final_xml="${xml_dir}/${base}.xml"

# Confirm every destination that would be replaced.
if [[ $choice == 3 ]]; then
  confirm_overwrite "$final_xml"
else
  confirm_overwrite "$final_light"
  confirm_overwrite "$final_dark"
  confirm_overwrite "$final_xml"
fi

if [[ $choice != 3 ]]; then
  install_dirs "$use_sudo" "$image_dir" "$xml_dir"
  install_file "$light_file" "$final_light" "$use_sudo"
  install_file "$dark_file" "$final_dark" "$use_sudo"
fi

backup_file "$final_xml" "$use_sudo"

tmp_xml=$(mktemp)
trap 'rm -f -- "$tmp_xml"' EXIT
write_xml "$tmp_xml" "$final_light" "$final_dark"
install_file "$tmp_xml" "$final_xml" "$use_sudo"

printf '\nCombo XML: %s\n' "$final_xml"
printf 'Light path in XML: %s\n' "$final_light"
printf 'Dark path in XML:  %s\n' "$final_dark"
printf '\nSelect "%s" in Settings -> Appearance -> Background.\n' "$display_name"
printf 'If it does not appear immediately, close and reopen Settings.\n'
