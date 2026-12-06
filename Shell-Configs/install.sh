#!/usr/bin/env bash
# One-shot installer for the Shell-Configs bundle: matching fish + bash shell
# environments (oh-my-posh thecyberden themes, synced env, eza/grep colours,
# zoxide + yazi helpers) plus optional spaceship-style root prompts.
#
# Usage:
#   bash install.sh                install user config, then ask about root
#   bash install.sh --user-only    install user config only (never runs sudo)
#   bash install.sh --with-root    install user config + root prompts (sudo)
#   bash install.sh --check        report what is installed / missing (read-only)
#   bash install.sh --help
#
# Behaviour:
#   - Existing files are backed up as <name>.bak.<YYYYmmdd-HHMMSS> before being
#     replaced; identical files are left untouched. Re-running is safe.
#   - Everything distro/machine specific is guarded in the config files
#     (CachyOS fish config, pacman/CachyOS aliases, Android SDK, bat man
#     pager, eza listings, tool inits): each piece activates only where its
#     tool/path exists, so this runs on any Linux system.
#   - oh-my-posh is downloaded with the official installer into ~/.local/bin
#     only if it is not already installed. Needs network; failure is a warning,
#     not an error (prompts fall back to plain PS1 until then).
#   - The root part runs root-setup.sh via sudo: pure-bash and pure-fish
#     prompts for root + --color=auto aliases for the real ls/grep (no eza,
#     no behaviour change).

set -euo pipefail

SRC_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
FILES_DIR="$SRC_DIR/files"
TS="$(date +%Y%m%d-%H%M%S)"

MODE="install"     # install | check
WITH_ROOT="ask"    # ask | no | yes

# --- helpers -------------------------------------------------------------------

info() { printf '==> %s\n' "$*"; }
step() { printf '    %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage: bash install.sh [option]

  (no option)   Install user config, then ask whether to set up root prompts
  --user-only   Install user config only (never runs sudo)
  --with-root   Install user config + root prompts (runs root-setup.sh via sudo)
  --check       Report what is installed and what is missing (changes nothing)
  -h, --help    Show this help

Existing files are backed up as <name>.bak.<timestamp> before being replaced.
EOF
}

# install_file <bundle-file> <destination>
# Backs up an existing, different destination file, then installs the bundle one.
install_file() {
    local src="$1" dest="$2"
    [ -f "$src" ] || die "bundle file missing: $src"
    install -d -m 0755 -- "$(dirname -- "$dest")"
    if [ -e "$dest" ] && cmp -s -- "$src" "$dest"; then
        step "unchanged: $dest"
        return 0
    fi
    if [ -e "$dest" ]; then
        cp -a -- "$dest" "$dest.bak.$TS"
        step "backup:    $dest -> $dest.bak.$TS"
    fi
    install -m 0644 -- "$src" "$dest"
    step "installed: $dest"
}

# check_file <bundle-file> <destination>
check_file() {
    local src="$1" dest="$2"
    if [ ! -e "$dest" ]; then
        step "missing:   $dest"
    elif cmp -s -- "$src" "$dest"; then
        step "ok:        $dest (matches bundle)"
    else
        step "differs:   $dest (bundle has an update)"
    fi
}

have_tool() {
    command -v "$1" >/dev/null 2>&1 || [ -x "$HOME/.local/bin/$1" ]
}

report_tools() {
    local t
    for t in oh-my-posh fish zoxide eza yazi bat; do
        if have_tool "$t"; then
            step "found:     $t"
        else
            step "missing:   $t"
        fi
    done
    if command -v fc-list >/dev/null 2>&1; then
        # NB: no `grep -q` here — under pipefail it would SIGPIPE fc-list and
        # report a false "missing" even when a match exists.
        if fc-list 2>/dev/null | grep -i 'nerd' >/dev/null; then
            step "found:     a Nerd Font (needed for prompt glyphs)"
        else
            step "missing:   a Nerd Font (prompt glyphs will not render)"
        fi
    fi
}

# --- modes ---------------------------------------------------------------------

run_check() {
    info "user configuration"
    check_file "$FILES_DIR/bash/bashrc"       "$HOME/.bashrc"
    check_file "$FILES_DIR/bash/bash_profile" "$HOME/.bash_profile"
    check_file "$FILES_DIR/oh-my-posh/theme-fish.omp.json" "$HOME/.config/oh-my-posh/theme-fish.omp.json"
    check_file "$FILES_DIR/oh-my-posh/theme-bash.omp.json" "$HOME/.config/oh-my-posh/theme-bash.omp.json"
    check_file "$FILES_DIR/fish/config.fish"  "$HOME/.config/fish/config.fish"
    check_file "$FILES_DIR/fish/functions/y.fish" "$HOME/.config/fish/functions/y.fish"

    info "tools"
    report_tools

    info "root setup"
    if [ -r /root/.config/bash/root-prompt.sh ]; then
        check_file "$FILES_DIR/bash/root-prompt.sh" "/root/.config/bash/root-prompt.sh"
    else
        step "not installed (or not readable without root) — sudo bash root-setup.sh to install"
    fi
}

install_user() {
    info "user configuration"
    install_file "$FILES_DIR/bash/bashrc"       "$HOME/.bashrc"
    install_file "$FILES_DIR/bash/bash_profile" "$HOME/.bash_profile"
    install_file "$FILES_DIR/oh-my-posh/theme-fish.omp.json" "$HOME/.config/oh-my-posh/theme-fish.omp.json"
    install_file "$FILES_DIR/oh-my-posh/theme-bash.omp.json" "$HOME/.config/oh-my-posh/theme-bash.omp.json"
    if command -v fish >/dev/null 2>&1; then
        install_file "$FILES_DIR/fish/config.fish"      "$HOME/.config/fish/config.fish"
        install_file "$FILES_DIR/fish/functions/y.fish" "$HOME/.config/fish/functions/y.fish"
    else
        warn "fish is not installed — skipping fish configuration"
    fi
}

install_oh_my_posh() {
    info "oh-my-posh"
    if have_tool oh-my-posh; then
        step "already installed — nothing to do"
        return 0
    fi
    step "installing into ~/.local/bin via the official installer (needs network)"
    mkdir -p "$HOME/.local/bin"
    if command -v curl >/dev/null 2>&1; then
        if curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin"; then
            step "oh-my-posh installed"
            return 0
        fi
    elif command -v wget >/dev/null 2>&1; then
        if wget -qO- https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin"; then
            step "oh-my-posh installed"
            return 0
        fi
    else
        warn "neither curl nor wget found — skipping oh-my-posh"
        return 0
    fi
    warn "oh-my-posh installation failed — prompts fall back to plain PS1 until you install it"
}

setup_root() {
    info "root prompts (spaceship-style bash + fish, colour aliases)"
    if [ "$WITH_ROOT" = "no" ]; then
        step "skipped (--user-only)"
        return 0
    fi
    if [ "$WITH_ROOT" = "ask" ]; then
        local reply=""
        if [ -t 0 ]; then
            read -r -p "    set up root prompts too (needs sudo)? [y/N] " reply || reply=""
        fi
        case "$reply" in
            [yY] | [yY][eE][sS]) ;;
            *) step "skipped"; return 0 ;;
        esac
    fi
    if sudo bash "$SRC_DIR/root-setup.sh"; then
        step "root setup done"
    else
        warn "root setup failed or was cancelled — rerun later with:  sudo bash $SRC_DIR/root-setup.sh"
    fi
}

# --- argument parsing ----------------------------------------------------------

while [ $# -gt 0 ]; do
    case "$1" in
        --user-only) WITH_ROOT="no" ;;
        --with-root) WITH_ROOT="yes" ;;
        --check)     MODE="check" ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
    shift
done

[ -d "$FILES_DIR" ] || die "files/ directory missing next to install.sh"

# The user part installs into the invoking user's home; running the whole
# installer under sudo would target /root instead. The root part invokes sudo
# itself, so install.sh must be run as the normal user.
[ "$(id -u)" -eq 0 ] && die "do not run with sudo — run as your normal user (the root part invokes sudo itself)"

# --- main ----------------------------------------------------------------------

if [ "$MODE" = "check" ]; then
    run_check
    exit 0
fi

info "installing Shell-Configs bundle"
report_tools
install_user
install_oh_my_posh
setup_root

info "done"
cat <<'EOF'

Open a new terminal (or run:  exec bash  /  exec fish)  to use the new setup.
Restore any file from its .bak.<timestamp> copy if you don't like the result.
EOF