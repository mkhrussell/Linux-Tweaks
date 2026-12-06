# ~/.config/bash/root-prompt.sh
# Spaceship-style prompt for root's bash — pure bash, NO oh-my-posh.
#
# Layout (mimics the oh-my-posh spaceship theme):
#
#   root@hostname in dirname on   main
#   ❯              <- light green on success, light red on error
#
# Colors follow the spaceship omp theme:
#   username@host bold red   (spaceship original: light yellow — swap RP_USER if you prefer)
#   "in"/"on" separators: white
#   path      cyan, folder style (last component only)
#   git       spaceship pink (#ff94df) with Nerd Font icons (branch, stash)
#   ❯         light green on success, light red on error
#
# Installed by root-setup.sh (Shell-Configs bundle) to /root/.config/bash/

# --- Colors -------------------------------------------------------------------
RP_USER='\[\e[1;31m\]'                    # "root@host" username — bold red
RP_SEP='\[\e[37m\]'                       # "in" / "on" separators — white
RP_PATH='\[\e[36m\]'                      # directory — cyan
RP_GIT='\[\e[38;2;255;148;223m\]'         # git segment — spaceship pink #ff94df
RP_GIT_BOLD='\[\e[1;38;2;255;148;223m\]' # bold pink (branch icon + name)
RP_OK='\[\e[92m\]'                        # ❯ on success — light green
RP_ERR='\[\e[91m\]'                       # ❯ on error — light red
RP_RESET='\[\e[0m\]'

# Nerd Font glyphs (same as the spaceship theme)
RP_GIT_ICON=''    # branch glyph (literal UTF-8, locale-proof)
RP_STASH_ICON=''  # stash glyph (literal UTF-8, locale-proof)

# --- Git segment (empty outside a git repo) ----------------------------------
__root_git() {
    local branch count part=""
    git rev-parse --git-dir >/dev/null 2>&1 || return 0

    # branch name, or short hash when detached HEAD
    branch=$(git symbolic-ref --short -q HEAD 2>/dev/null)
    [ -z "$branch" ] && branch=$(git rev-parse --short HEAD 2>/dev/null)
    [ -z "$branch" ] && return 0

    part=" ${RP_SEP}on${RP_RESET} ${RP_GIT_BOLD}${RP_GIT_ICON} ${branch}${RP_RESET}"

    # stash count (if any)
    count=$(git stash list 2>/dev/null | wc -l)
    [ "$count" -gt 0 ] && part="${part} ${RP_GIT}${RP_STASH_ICON} ${count}${RP_RESET}"

    printf '%s' "$part"
}

# --- Prompt -------------------------------------------------------------------
__root_prompt() {
    local code=$?
    local arrow=$RP_OK
    local dir=${PWD##*/}
    [ -z "$dir" ] && dir="/"

    [ "$code" -ne 0 ] && arrow=$RP_ERR

    PS1="${RP_USER}\u@\h${RP_RESET} ${RP_SEP}in${RP_RESET} ${RP_PATH}${dir}${RP_RESET}$(__root_git)\n${arrow}❯ ${RP_RESET}"
}

# Chain with any existing PROMPT_COMMAND (e.g. the terminal-title hook from
# /etc/bash.bashrc). Prepended so __root_prompt still sees the real exit code
# of your last command for the red/green arrow.
case "$(declare -p PROMPT_COMMAND 2>&1)" in
    "declare -a"*) PROMPT_COMMAND=(__root_prompt "${PROMPT_COMMAND[@]}") ;;
    *)             PROMPT_COMMAND="__root_prompt;${PROMPT_COMMAND:-}" ;;
esac