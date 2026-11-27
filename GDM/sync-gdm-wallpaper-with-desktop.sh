#!/usr/bin/env bash
#
# sync-gdm-wallpaper-with-desktop.sh — copy the current GNOME monitor layout and wallpaper into GDM.
#
# Run this manually, as your normal desktop user, from a terminal inside your
# GNOME session (so gsettings/dconf read YOUR session settings). It asks for
# sudo only when it needs to write system files. It never restarts GDM.
#
# Usage:
#   ./sync-gdm-wallpaper-with-desktop.sh            apply current desktop wallpaper + monitor layout
#   ./sync-gdm-wallpaper-with-desktop.sh --check    show what would be synced (read-only)
#
# Optional environment variables:
#   GDM_WALLPAPER_MODE=per-monitor|span|custom   (default: per-monitor)
#   GDM_WALLPAPER_SIZE="2560px 1440px"          (used with mode=custom)
#   GDM_WALLPAPER_REPEAT=repeat|no-repeat       (used with mode=custom)
#
set -euo pipefail

readonly WALL_DIR='/usr/local/share/backgrounds/gdm-sync'
readonly GDM_PROFILE='/etc/dconf/profile/gdm'
readonly GDM_DB_DIR='/etc/dconf/db/gdm.d'
readonly GDM_KEYFILE="${GDM_DB_DIR}/20-gdm-sync"
readonly GLOBAL_MONITORS='/etc/xdg/monitors.xml'
readonly THEME_GRESOURCE='/usr/share/gnome-shell/gnome-shell-theme.gresource'
readonly THEME_BACKUP='/usr/share/gnome-shell/gnome-shell-theme-original.gresource'

info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# GVariant string escaping for dconf keyfiles (backslash and single quote).
gv_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e "s/'/\\\\'/g"
}

# Print "WIDTH HEIGHT" in logical pixels for the primary monitor.
# Example: mode 3840x2160 with scale 1.5 -> 2560 1440.
compute_monitor_size() {
  python3 - "$1" <<'PY'
import sys
import xml.etree.ElementTree as ET

width = height = 0
try:
    root = ET.parse(sys.argv[1]).getroot()
    for config in root.findall('configuration'):
        for logical in config.findall('logicalmonitor'):
            primary = logical.find('primary')
            if primary is None or (primary.text or '').strip() != 'yes':
                continue
            monitor = logical.find('monitor')
            mode = monitor.find('mode') if monitor is not None else None
            if mode is None:
                continue
            mode_w = float(mode.findtext('width'))
            mode_h = float(mode.findtext('height'))
            scale_el = logical.find('scale')
            scale = float(scale_el.text) if scale_el is not None and scale_el.text else 1.0
            if scale > 0:
                width, height = round(mode_w / scale), round(mode_h / scale)
except Exception:
    pass
print(width, height)
PY
}

mode='apply'
case "${1:-}" in
  ''|--apply) ;;
  --check) mode='check' ;;
  -h|--help)
    printf 'Usage: %s [--apply|--check]\n' "$0"
    printf 'Env:   GDM_WALLPAPER_MODE=per-monitor|span|custom\n'
    exit 0
    ;;
  *) die "Unknown option: $1 (use --apply, --check or --help)" ;;
esac

[[ $EUID -ne 0 ]] || die 'Run this as your normal user, not as root.'
for tool in gsettings sudo python3 ffmpeg gresource glib-compile-resources; do
  command -v "$tool" >/dev/null || die "$tool is required."
done
[[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || \
  die 'No session bus found. Start this from a terminal in your GNOME session.'

# ---------------------------------------------------------------------------
# Read the wallpaper the desktop is actually showing.
# GNOME 51 picks picture-uri or picture-uri-dark based on
# org.gnome.desktop.interface color-scheme.
# ---------------------------------------------------------------------------
color_scheme=$(gsettings get org.gnome.desktop.interface color-scheme | sed -e "s/^'//" -e "s/'$//")
if [[ $color_scheme == 'prefer-dark' ]]; then
  wallpaper_key='picture-uri-dark'
else
  wallpaper_key='picture-uri'
fi

wallpaper_uri=$(gsettings get org.gnome.desktop.background "$wallpaper_key" | sed -e "s/^'//" -e "s/'$//")
picture_options=$(gsettings get org.gnome.desktop.background picture-options | sed -e "s/^'//" -e "s/'$//")
primary_color=$(gsettings get org.gnome.desktop.background primary-color | sed -e "s/^'//" -e "s/'$//")
secondary_color=$(gsettings get org.gnome.desktop.background secondary-color | sed -e "s/^'//" -e "s/'$//")
shading_type=$(gsettings get org.gnome.desktop.background color-shading-type | sed -e "s/^'//" -e "s/'$//")

if [[ -z $wallpaper_uri || $wallpaper_uri == "''" ]]; then
  warn 'Current background key is empty; trying the other variant.'
  if [[ $wallpaper_key == 'picture-uri-dark' ]]; then
    wallpaper_key='picture-uri'
  else
    wallpaper_key='picture-uri-dark'
  fi
  wallpaper_uri=$(gsettings get org.gnome.desktop.background "$wallpaper_key" | sed -e "s/^'//" -e "s/'$//")
fi
[[ -n $wallpaper_uri && $wallpaper_uri != "''" ]] || die 'No wallpaper URI found in gsettings.'

source_wallpaper=${wallpaper_uri#file://}
[[ $source_wallpaper != "$wallpaper_uri" ]] || die "Wallpaper is not a local file: $wallpaper_uri"
source_wallpaper=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1]))' "$source_wallpaper")

# GNOME wallpaper-list XML (the light/dark combo format) may be stored directly
# in picture-uri. Resolve it to the image for the current color scheme.
combo_options=''
if [[ ${source_wallpaper,,} == *.xml ]]; then
  [[ -f $source_wallpaper && -r $source_wallpaper ]] || \
    die "Wallpaper XML not readable: $source_wallpaper"

  mapfile -t combo_info < <(python3 - "$source_wallpaper" "$color_scheme" <<'PY'
import pathlib
import sys
import xml.etree.ElementTree as ET

xml_path = pathlib.Path(sys.argv[1]).resolve()
scheme = sys.argv[2]
try:
    wallpaper = ET.parse(xml_path).getroot().find('wallpaper')
    if wallpaper is None:
        raise ValueError('no <wallpaper> element')

    def image_path(tag):
        node = wallpaper.find(tag)
        if node is None or not (node.text or '').strip():
            return None
        path = pathlib.Path(node.text.strip())
        return str(path if path.is_absolute() else (xml_path.parent / path).resolve())

    light = image_path('filename')
    dark = image_path('filename-dark')
    chosen = dark if (scheme == 'prefer-dark' and dark) else (light or dark)
    if not chosen:
        raise ValueError('no usable <filename> or <filename-dark>')

    options_node = wallpaper.find('options')
    options = (options_node.text or '').strip() if options_node is not None else ''

    print(chosen)
    print(options)
except Exception as exc:
    print(f'ERROR: could not read wallpaper XML {xml_path}: {exc}', file=sys.stderr)
PY
  )
  ((${#combo_info[@]} >= 1)) || die "Could not resolve wallpaper XML: $source_wallpaper"
  source_wallpaper=${combo_info[0]}
  combo_options=${combo_info[1]:-}
  [[ -z $combo_options ]] || picture_options=$combo_options
  printf 'Resolved combo XML: %s (%s)\n' "$source_wallpaper" "$picture_options"
fi

monitors_source="${HOME}/.config/monitors.xml"
base_name=$(basename -- "$source_wallpaper")
extension=${base_name##*.}
[[ $extension != "$base_name" ]] || extension='jpg'

# ---------------------------------------------------------------------------
# Decide how the login wallpaper is rendered.
#
# The GDM background is a single CSS actor covering the whole virtual stage.
# We therefore prepare a tile that is already the size and aspect ratio of one
# logical monitor, then repeat it. Pre-cropping is necessary because St CSS
# cannot do "cover" per monitor; "cover" would apply to the whole stage.
# ---------------------------------------------------------------------------
mode_source='default (per-monitor)'
if [[ -n ${GDM_WALLPAPER_MODE:-} ]]; then
  wallpaper_mode=$GDM_WALLPAPER_MODE
  mode_source='GDM_WALLPAPER_MODE'
elif [[ $picture_options == spanned ]]; then
  # gsettings picture-options=spanned means one image covers the whole virtual
  # desktop. Mirror that instead of cropping/tiling one monitor.
  wallpaper_mode='span'
  mode_source='picture-options=spanned'
else
  wallpaper_mode='per-monitor'
fi

crop_wallpaper=false
target_w=0
target_h=0

case "$wallpaper_mode" in
  per-monitor)
    read -r target_w target_h <<< "$(compute_monitor_size "$monitors_source")"
    if (( target_w > 0 && target_h > 0 )); then
      background_size="${target_w}px ${target_h}px"
      background_repeat='repeat'
      background_position='0px 0px'
      crop_wallpaper=true
    else
      warn 'Could not read monitor size; falling back to span mode.'
      wallpaper_mode='span (fallback)'
      background_size='cover'
      background_repeat='no-repeat'
      background_position='center'
    fi
    ;;
  span)
    background_size='cover'
    background_repeat='no-repeat'
    background_position='center'
    ;;
  custom)
    cleaned_size=${GDM_WALLPAPER_SIZE//px/}
    read -r target_w target_h <<< "$cleaned_size"
    if [[ $target_w =~ ^[0-9]+$ && $target_h =~ ^[0-9]+$ ]] && (( target_w > 0 && target_h > 0 )); then
      background_size="${target_w}px ${target_h}px"
      background_repeat=${GDM_WALLPAPER_REPEAT:-no-repeat}
      background_position='center'
      crop_wallpaper=true
    else
      die "Invalid GDM_WALLPAPER_SIZE: ${GDM_WALLPAPER_SIZE:-<unset>} (example: \"2560px 1440px\")"
    fi
    ;;
  *) die "Invalid GDM_WALLPAPER_MODE: $wallpaper_mode" ;;
esac

theme_wallpaper_ext=$extension
if [[ $crop_wallpaper == true ]]; then
  theme_wallpaper_ext='png'
fi

if [[ $mode == 'check' ]]; then
  printf 'Desktop user:        %s\n' "$(id -un)"
  printf 'Color scheme:        %s (using %s)\n' "$color_scheme" "$wallpaper_key"
  printf 'Desktop wallpaper:   %s\n' "$wallpaper_uri"
  printf 'Readable file:       %s\n' "$([[ -r $source_wallpaper ]] && echo yes || echo NO)"
  printf 'Picture options:     %s\n' "$picture_options"
  printf 'Mode source:         %s\n' "$mode_source"
  printf 'Monitor layout:      %s (%s)\n' "$monitors_source" \
    "$([[ -f $monitors_source ]] && echo present || echo MISSING)"
  printf 'Theme gresource:     %s (%s)\n' "$THEME_GRESOURCE" \
    "$([[ -f $THEME_GRESOURCE ]] && echo present || echo MISSING)"
  printf 'Wallpaper mode:      %s\n' "$wallpaper_mode"
  printf '  background-size:    %s\n' "$background_size"
  printf '  background-repeat:  %s\n' "$background_repeat"
  printf '  background-position:%s\n' "$background_position"
  printf '  Pre-cropped tile:   %s (%s)\n' "$crop_wallpaper" \
    "$([[ $crop_wallpaper == true ]] && echo "${target_w}x${target_h} preserving aspect ratio" || echo original image)"
  printf 'GDM dconf profile:   %s (%s)\n' "$GDM_PROFILE" \
    "$([[ -f $GDM_PROFILE ]] && echo present || echo MISSING)"
  printf 'GDM keyfile:         %s (%s)\n' "$GDM_KEYFILE" \
    "$([[ -f $GDM_KEYFILE ]] && echo present || echo MISSING)"
  exit 0
fi

[[ -f $source_wallpaper && -r $source_wallpaper ]] || die "Wallpaper file not readable: $source_wallpaper"
[[ -f $THEME_GRESOURCE ]] || die "GNOME Shell theme gresource not found: $THEME_GRESOURCE"

# ---------------------------------------------------------------------------
# Root operations start here.
# ---------------------------------------------------------------------------
sudo -v
workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT

# 1. Put the image somewhere the greeter and the theme build can read.
dest_name="current-wallpaper.${extension}"
dest_wallpaper="${WALL_DIR}/${dest_name}"
gv_uri="file://${dest_wallpaper}"

info "Installing wallpaper to ${dest_wallpaper}"
sudo install -d -m 755 "$WALL_DIR"
sudo install -m 644 "$source_wallpaper" "$dest_wallpaper"
sudo find "$WALL_DIR" -maxdepth 1 -type f -name 'current-wallpaper.*' ! -name "$dest_name" -delete

# 2. Extract the currently installed theme BEFORE creating the new tile.
#    Otherwise an old gdm-wallpaper.* from a previous sync would overwrite it.
info "Extracting ${THEME_GRESOURCE}"
for resource in $(gresource list "$THEME_GRESOURCE"); do
  relative=${resource#/org/gnome/shell/theme/}
  [[ $relative != "$resource" ]] || continue
  mkdir -p "${workdir}/$(dirname "$relative")"
  gresource extract "$THEME_GRESOURCE" "$resource" > "${workdir}/${relative}"
done

# Remove stale embedded wallpapers from earlier runs.
find "$workdir" -maxdepth 1 -type f -name 'gdm-wallpaper.*' -delete

# 3. Prepare the tile that will be embedded in the theme.
#    GNOME desktop uses picture-options=zoom: scale to cover, center crop.
if [[ $crop_wallpaper == true ]]; then
  info "Cropping wallpaper to ${target_w}x${target_h} (aspect ratio preserved)"
  ffmpeg -y -hide_banner -loglevel error -i "$source_wallpaper" \
    -vf "scale=${target_w}:${target_h}:force_original_aspect_ratio=increase:flags=lanczos,crop=${target_w}:${target_h},format=rgb24" \
    -frames:v 1 "${workdir}/gdm-wallpaper.${theme_wallpaper_ext}"
else
  install -m 644 "$source_wallpaper" "${workdir}/gdm-wallpaper.${theme_wallpaper_ext}"
fi

# 4. Patch and rebuild the gresource. This is what actually draws the GDM
#    background in GNOME 51: greeter mode skips the normal desktop background
#    actors and uses the theme CSS instead.
info "Rebuilding ${THEME_GRESOURCE} with wallpaper"

python3 - "$workdir" "$theme_wallpaper_ext" "$background_size" "$background_repeat" "$background_position" <<'PY'
import pathlib
import re
import sys

workdir = pathlib.Path(sys.argv[1])
extension, size, repeat, position = sys.argv[2:6]
block = (
    '#lockDialogGroup {\n'
    '  background-color: #222226;\n'
    f'  background-image: url("gdm-wallpaper.{extension}");\n'
    f'  background-size: {size};\n'
    f'  background-repeat: {repeat};\n'
    f'  background-position: {position};\n'
    '}'
)
for name in ('gnome-shell-dark.css', 'gnome-shell-light.css'):
    path = workdir / name
    if not path.exists():
        continue
    text = path.read_text()
    patched, count = re.subn(r'#lockDialogGroup\s*\{[^}]*\}', block, text, count=1)
    if count == 0:
        patched = text.rstrip() + '\n\n' + block + '\n'
    path.write_text(patched + ('\n' if not patched.endswith('\n') else ''))
PY

python3 - "$workdir" > "${workdir}/theme.gresource.xml" <<'PY'
import html
import pathlib
import sys

workdir = pathlib.Path(sys.argv[1])
files = sorted(
    p.relative_to(workdir).as_posix()
    for p in workdir.rglob('*')
    if p.is_file() and p.name not in ('out.gresource', 'theme.gresource.xml')
)
print('<?xml version="1.0" encoding="UTF-8"?>')
print('<gresources>')
print('  <gresource prefix="/org/gnome/shell/theme">')
for name in files:
    print(f'    <file>{html.escape(name, quote=True)}</file>')
print('  </gresource>')
print('</gresources>')
PY

(
  cd "$workdir"
  glib-compile-resources --target=out.gresource theme.gresource.xml
)

if [[ ! -f $THEME_BACKUP ]]; then
  sudo cp -p "$THEME_GRESOURCE" "$THEME_BACKUP"
  info "Saved original theme to ${THEME_BACKUP}"
fi
sudo install -m 644 "${workdir}/out.gresource" "$THEME_GRESOURCE"

# 5. Keep the dconf keys too: they affect the in-session lock screen on GNOME 51
#    (the GDM greeter background itself comes from the theme above).
info "Ensuring ${GDM_PROFILE}"
sudo install -d -m 755 /etc/dconf/profile
if [[ ! -f $GDM_PROFILE ]] || ! grep -q '^system-db:gdm$' "$GDM_PROFILE"; then
  if [[ -f $GDM_PROFILE ]]; then
    sudo cp -p "$GDM_PROFILE" "${GDM_PROFILE}.bak.$(date +%Y%m%d%H%M%S)"
    warn 'Existing dconf profile was backed up and replaced.'
  fi
  printf 'user-db:user\nsystem-db:gdm\nfile-db:/usr/share/gdm/greeter-dconf-defaults\n' | \
    sudo tee "$GDM_PROFILE" >/dev/null
fi

info "Writing ${GDM_KEYFILE}"
sudo install -d -m 755 "$GDM_DB_DIR"
[[ ! -f $GDM_KEYFILE ]] || sudo cp -p "$GDM_KEYFILE" "${GDM_KEYFILE}.bak.$(date +%Y%m%d%H%M%S)"
{
  printf '[org/gnome/desktop/background]\n'
  printf "picture-uri='%s'\n" "$(gv_escape "$gv_uri")"
  printf "picture-uri-dark='%s'\n" "$(gv_escape "$gv_uri")"
  printf "picture-options='%s'\n" "$(gv_escape "$picture_options")"
  printf "primary-color='%s'\n" "$(gv_escape "$primary_color")"
  printf "secondary-color='%s'\n" "$(gv_escape "$secondary_color")"
  printf "color-shading-type='%s'\n" "$(gv_escape "$shading_type")"
  printf '\n[org/gnome/desktop/screensaver]\n'
  printf "picture-uri='%s'\n" "$(gv_escape "$gv_uri")"
  printf "picture-options='%s'\n" "$(gv_escape "$picture_options")"
} | sudo tee "$GDM_KEYFILE" >/dev/null

sudo dconf update

# 6. Copy the monitor arrangement (positions, resolution, refresh rate, scale,
#    primary monitor) to every location Mutter/GDM reads.
if [[ -f $monitors_source ]]; then
  info 'Syncing monitor layout'
  sudo install -d -m 755 /etc/xdg
  [[ ! -f $GLOBAL_MONITORS ]] || sudo cp -p "$GLOBAL_MONITORS" "${GLOBAL_MONITORS}.bak"
  sudo install -m 644 "$monitors_source" "$GLOBAL_MONITORS"

  # GDM 50+ uses a dynamic per-seat greeter user (e.g. UID 60578) whose config
  # dir is /var/lib/gdm/seat*/config. Match its current owner numerically.
  for config_dir in /var/lib/gdm/seat*/config; do
    [[ -d $config_dir ]] || continue
    owner_uid=$(stat -c '%u' "$config_dir")
    owner_gid=$(stat -c '%g' "$config_dir")
    sudo install -o "$owner_uid" -g "$owner_gid" -m 644 \
      "$monitors_source" "${config_dir}/monitors.xml"
    info "  -> ${config_dir}/monitors.xml (owner ${owner_uid}:${owner_gid})"
  done

  # Legacy location, kept for older GDM versions if the directory exists.
  if [[ -d /var/lib/gdm/.config ]]; then
    sudo install -o root -g root -m 644 "$monitors_source" /var/lib/gdm/.config/monitors.xml
  fi
else
  warn "${monitors_source} not found; monitor layout was NOT synced."
  warn 'Set up your monitors in GNOME Settings -> Displays first, then re-run.'
fi

info 'Done. Verification:'
printf '  GDM theme wallpaper: %s\n' "$(gresource list "$THEME_GRESOURCE" | grep 'gdm-wallpaper' || echo MISSING)"
printf '  CSS: background-size: %s; background-repeat: %s; background-position: %s\n' \
  "$background_size" "$background_repeat" "$background_position"
if [[ $crop_wallpaper == true ]]; then
  printf '  Tile size:           %sx%s (aspect ratio preserved, center-cropped)\n' "$target_w" "$target_h"
fi
printf '  GDM dconf background: %s\n' "$(sudo env DCONF_PROFILE=gdm dconf read /org/gnome/desktop/background/picture-uri)"
printf '  Global layout:       %s\n' "$GLOBAL_MONITORS"
printf '\nChanges take effect the next time GDM starts (log out or reboot).\n'
printf 'To test immediately, switch to a TTY and run: sudo systemctl restart gdm\n'
printf '(That will terminate your current graphical session.)\n'
