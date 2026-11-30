#!/usr/bin/env bash
#
# install.sh — install CachyYaru themes and icons into the current user's home.
#
# Nothing outside $HOME is changed and no GNOME service is restarted. The
# script only copies files; use --apply if you also want it to update your
# gsettings theme keys.
#
# Usage:
#   ./install.sh --list                       show available theme names
#   ./install.sh --check --all                show what --all would do
#   ./install.sh CachyYaru CachyYaru-dark     install one or more themes
#   ./install.sh --all                        install every variant
#   ./install.sh --apply CachyYaru-dark       install and select it in GNOME
#   ./install.sh --uninstall CachyYaru-dark   remove installed copies
#
# Options:
#   --force      replace existing folders without asking
#   --yes        assume "yes" when uninstalling
#   -h, --help   show this help
#
set -euo pipefail

readonly HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly THEMES_SRC="${HERE}/themes"
readonly ICONS_SRC="${HERE}/icons"
readonly THEMES_DST="${HOME}/.themes"
readonly ICONS_DST="${HOME}/.local/share/icons"

info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: install.sh [OPTIONS] [THEME ...]

Install CachyYaru themes into ~/.themes and matching icons into
~/.local/share/icons. With no THEME, at least one option is required.

Options:
  --list          show available theme names
  --all           install every variant
  --apply NAME    install NAME, then select it in gsettings
  --uninstall     remove installed copies of the named themes
  --check         dry run; print actions without changing files
  --force         replace existing folders without asking
  --yes           assume "yes" when uninstalling
  -h, --help      show this help

Examples:
  ./install.sh --list
  ./install.sh --check CachyYaru CachyYaru-dark
  ./install.sh CachyYaru-dark
  ./install.sh --apply CachyYaru-dark
  ./install.sh --uninstall CachyYaru-dark
EOF
}

available() {
  local dir
  for dir in "${THEMES_SRC}"/CachyYaru*; do
    [[ -d $dir ]] || continue
    basename -- "$dir"
  done
}

is_available() {
  local name=$1
  [[ $name =~ ^CachyYaru(-[a-z]+)*(-dark)?$ ]] || return 1
  [[ -d ${THEMES_SRC}/${name} && -d ${ICONS_SRC}/${name} ]]
}

confirm() {
  local prompt=$1 answer
  [[ $yes -eq 1 ]] && return 0
  [[ $force -eq 1 ]] && return 0
  printf '%s [y/N] ' "$prompt" >&2
  read -r answer || return 1
  case ${answer,,} in y|yes) return 0 ;; *) return 1 ;; esac
}

install_one() {
  local name=$1 theme_src=${THEMES_SRC}/$1 icon_src=${ICONS_SRC}/$1
  local theme_dst=${THEMES_DST}/$1 icon_dst=${ICONS_DST}/$1

  is_available "$name" || die "Unknown CachyYaru theme: $name (try --list)"

  if [[ $dry_run -eq 1 ]]; then
    printf 'would install theme: %s -> %s\n' "$theme_src" "$theme_dst"
    printf 'would install icons: %s -> %s\n' "$icon_src" "$icon_dst"
    return 0
  fi

  for target in "$theme_dst" "$icon_dst"; do
    if [[ -e $target || -L $target ]]; then
      confirm "Replace existing $target?" || {
        warn "Skipping $name; destination already exists."
        return 0
      }
      rm -rf -- "$target"
    fi
  done

  mkdir -p -- "$THEMES_DST" "$ICONS_DST"
  cp -a -- "$theme_src" "$theme_dst"
  cp -a -- "$icon_src" "$icon_dst"
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -q "$icon_dst" || \
      warn "Could not update icon cache for $icon_dst"
  fi
  info "Installed $name"
}

uninstall_one() {
  local name=$1
  local theme_dst=${THEMES_DST}/$1 icon_dst=${ICONS_DST}/$1
  local found=0 target

  is_available "$name" || die "Unknown CachyYaru theme: $name (try --list)"

  for target in "$theme_dst" "$icon_dst"; do
    [[ -e $target || -L $target ]] && found=1
  done
  if [[ $found -eq 0 ]]; then
    info "Nothing installed for $name"
    return 0
  fi

  if [[ $dry_run -eq 1 ]]; then
    [[ ! -e $theme_dst && ! -L $theme_dst ]] || printf 'would remove theme: %s\n' "$theme_dst"
    [[ ! -e $icon_dst && ! -L $icon_dst ]] || printf 'would remove icons: %s\n' "$icon_dst"
    return 0
  fi

  confirm "Remove installed copies of $name?" || {
    warn "Skipping $name; nothing removed."
    return 0
  }
  for target in "$theme_dst" "$icon_dst"; do
    if [[ -e $target || -L $target ]]; then
      rm -rf -- "$target"
      info "Removed $target"
    fi
  done
}

apply_one() {
  local name=$1 scheme='default'
  is_available "$name" || die "Unknown CachyYaru theme: $name (try --list)"
  [[ ${name##*-} == dark ]] && scheme='prefer-dark'

  if [[ $dry_run -eq 1 ]]; then
    printf 'would set gtk-theme=%s icon-theme=%s color-scheme=%s\n' "$name" "$name" "$scheme"
    return 0
  fi

  command -v gsettings >/dev/null || die 'gsettings is required for --apply.'
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || \
    die 'No session bus found. Run this from a terminal in your GNOME session.'

  gsettings set org.gnome.desktop.interface gtk-theme "$name"
  gsettings set org.gnome.desktop.interface icon-theme "$name"
  gsettings set org.gnome.desktop.interface color-scheme "$scheme"
  info "Selected $name (GTK, icons, colour scheme)"

  if gsettings list-schemas | grep -qx 'org.gnome.shell.extensions.user-theme'; then
    gsettings set org.gnome.shell.extensions.user-theme name "$name"
    info "Selected $name for GNOME Shell (log out/in if it does not appear)"
  else
    warn 'User Themes extension is not installed; shell theme was not selected.'
  fi
}

mode=install
dry_run=0
force=0
yes=0
names=()

while (($#)); do
  case $1 in
    --list) mode=list ;;
    --all) mode=all ;;
    --uninstall) mode=uninstall ;;
    --apply) mode=apply ;;
    --check) dry_run=1 ;;
    --force) force=1 ;;
    --yes) yes=1 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; break ;;
    -*) die "Unknown option: $1 (use --help)" ;;
    *) names+=("$1") ;;
  esac
  shift
done
(($# == 0)) || { names+=("$@"); }

[[ -d $THEMES_SRC && -d $ICONS_SRC ]] || die "Theme sources not found under $HERE"

case $mode in
  list)
    for name in $(available); do
      if [[ $name == *-dark ]]; then
        printf '%-28s dark\n' "$name"
      else
        printf '%-28s light\n' "$name"
      fi
    done
    ;;
  all)
    names=($(available))
    for name in "${names[@]}"; do install_one "$name"; done
    info 'Done. Use --apply NAME to select a theme, or set it in GNOME Tweaks.'
    ;;
  install)
    ((${#names[@]} > 0)) || { usage >&2; die 'Give at least one theme name (or use --all).'; }
    for name in "${names[@]}"; do install_one "$name"; done
    info 'Done. Use --apply NAME to select a theme, or set it in GNOME Tweaks.'
    ;;
  apply)
    ((${#names[@]} == 1)) || die '--apply takes exactly one theme name.'
    install_one "${names[0]}"
    apply_one "${names[0]}"
    ;;
  uninstall)
    ((${#names[@]} > 0)) || die 'Give at least one theme name to uninstall.'
    for name in "${names[@]}"; do uninstall_one "$name"; done
    info 'Done.'
    ;;
esac
