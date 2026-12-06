#!/usr/bin/env bash
# Installs the spaceship-style root prompts (pure bash + pure fish, no
# oh-my-posh) and colour aliases for root's real ls/grep tools.
#
# The main install.sh runs this for you via sudo; you can also run it
# standalone from this folder:
#
#   sudo bash root-setup.sh
#
# What it does (all under /root, idempotent — safe to re-run):
# - copies files/bash/root-prompt.sh   to /root/.config/bash/root-prompt.sh
# - copies files/bash/root-prompt.fish to /root/.config/fish/functions/fish_prompt.fish
#   (a user function overrides any system-wide vendor fish prompt) and adds
#   fish_greeting.fish (silences the greeting, matching the bash session)
# - makes /root/.bashrc source the bash prompt (creates .bashrc if missing)
# - adds --color=auto aliases for the real ls/grep tools (colour only; no eza,
#   no behaviour change; --color=auto stays colourless when piped)
# - creates /root/.bash_profile ONLY if root has no login-init file at all
#   (so an existing .bash_profile/.bash_login/.profile is never shadowed)

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "error: please run with sudo:  sudo bash $0" >&2
    exit 1
fi

SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# Locate the prompt files: repo layout (files/bash/) first, then next to self.
PROMPT_SRC=""
for cand in "$SELF_DIR/files/bash/root-prompt.sh" "$SELF_DIR/root-prompt.sh"; do
    if [ -f "$cand" ]; then PROMPT_SRC="$cand"; break; fi
done
if [ -z "$PROMPT_SRC" ]; then
    echo "error: root-prompt.sh not found (expected files/bash/root-prompt.sh next to this script)" >&2
    exit 1
fi
FISH_PROMPT_SRC="${PROMPT_SRC%root-prompt.sh}root-prompt.fish"
if [ ! -f "$FISH_PROMPT_SRC" ]; then
    echo "error: root-prompt.fish not found next to root-prompt.sh" >&2
    exit 1
fi

DEST_DIR=/root/.config/bash
install -d -m 0755 "$DEST_DIR"
install -m 0644 "$PROMPT_SRC" "$DEST_DIR/root-prompt.sh"
echo "installed: $DEST_DIR/root-prompt.sh (bash prompt)"

# --- root's fish (e.g. `sudo -s`): same spaceship-style prompt -----------------
if command -v fish >/dev/null 2>&1; then
    FISH_FN_DIR=/root/.config/fish/functions
    install -d -m 0755 "$FISH_FN_DIR"
    install -m 0644 "$FISH_PROMPT_SRC" "$FISH_FN_DIR/fish_prompt.fish"
    cat > "$FISH_FN_DIR/fish_greeting.fish" <<'EOF'
# Silence fish's default greeting for root (parity with the bash root prompt)
function fish_greeting
end
EOF
    echo "installed: $FISH_FN_DIR/fish_prompt.fish + fish_greeting.fish (fish prompt)"
else
    echo "skipped: fish prompt (fish is not installed)"
fi

# --- /root/.bashrc: create if missing, then source the prompt (idempotent) ---
if [ ! -f /root/.bashrc ]; then
    cat > /root/.bashrc <<'EOF'
# ~/.bashrc — root
# If not running interactively, don't do anything
[[ $- != *i* ]] && return

EOF
fi
if ! grep -qF 'root-prompt.sh' /root/.bashrc; then
    printf '\n# Spaceship-style prompt (pure bash, no oh-my-posh)\n. /root/.config/bash/root-prompt.sh\n' >> /root/.bashrc
    echo "updated: /root/.bashrc (added source line)"
fi

# --- /root/.bashrc: colour the REAL system tools (no eza, no behaviour change) --
# Just adds --color=auto to ls/grep/etc.: same tools, same output, colour only.
# GNU ls colourises dirs/symlinks/executables from built-in defaults even with
# LS_COLORS unset. Upgrade-safe: strips any earlier colour block first, so
# re-running replaces an older block if one happens to be present.
if grep -qF 'root color aliases' /root/.bashrc; then
    sed -i '/^# >>> root color aliases >>>$/,/^# <<< root color aliases <<<$/d' /root/.bashrc
fi
cat >> /root/.bashrc <<'EOF'

# >>> root color aliases >>>
# Colour the real system tools in place (no eza; --color=auto only in a terminal).
alias ls='ls --color=auto'
alias grep='grep --color=auto'
alias dir='dir --color=auto'
alias vdir='vdir --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
# <<< root color aliases <<<
EOF
echo "updated: /root/.bashrc (colour aliases: ls/grep --color=auto)"

# --- login shells (sudo -i, su -): only create .bash_profile if none exists ---
if [ ! -e /root/.bash_profile ] && [ ! -e /root/.bash_login ] && [ ! -e /root/.profile ]; then
    cat > /root/.bash_profile <<'EOF'
# ~/.bash_profile — root: load user config from .bashrc
if [ -f ~/.bashrc ]; then
    . ~/.bashrc
fi
EOF
    echo "created: /root/.bash_profile (so sudo -i / su - load the prompt)"
fi

echo "done: root prompts installed. Try:  sudo -i  (bash)  or  sudo -s  (fish)"