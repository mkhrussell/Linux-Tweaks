# root-prompt.fish — spaceship-style prompt for root's fish (e.g. via `sudo -s`)
# Pure fish, NO oh-my-posh. Mirrors root-prompt.sh (the bash root prompt).
#
# Layout:
#   root@hostname in dirname on   main
#   ❯              <- light green on success, light red on error
#
# Installed by root-setup.sh (Shell-Configs bundle) to:
#   /root/.config/fish/functions/fish_prompt.fish
# (a user function overrides CachyOS's system-wide "pure" vendor prompt)

# --- Colors (same palette as the bash root prompt) ---------------------------
# fish has no bash-style $'...' quoting, and double quotes don't expand \e,
# so real ESC bytes come from printf (one-shot, at autoload).
set -g __rp_user  (printf '\e[1;31m')                  # root@host — bold red
set -g __rp_sep   (printf '\e[37m')                    # "in" / "on" separators — white
set -g __rp_path  (printf '\e[36m')                    # directory — cyan
set -g __rp_git   (printf '\e[38;2;255;148;223m')      # git segment — spaceship pink #ff94df
set -g __rp_gitb  (printf '\e[1;38;2;255;148;223m')    # bold pink (branch icon + name)
set -g __rp_ok    (printf '\e[92m')                    # ❯ on success — light green
set -g __rp_err   (printf '\e[91m')                    # ❯ on error — light red
set -g __rp_reset (printf '\e[0m')

# Nerd Font glyphs (same as the spaceship theme / bash version)
set -g __rp_git_icon   (printf '\ue0a0')   # branch glyph
set -g __rp_stash_icon (printf '\ueb4b')  # stash glyph

# Hostname up to the first dot (like bash's %h) — computed once at load
set -g __rp_host (uname -n | string replace -r '\..*$' '')

function fish_prompt
    # last command's exit status (same source pure uses)
    set -l code $pipestatus[-1]
    set -l arrow $__rp_ok
    test $code -ne 0; and set arrow $__rp_err

    # folder-style path (last component only), like the bash version
    set -l dir (path basename -- $PWD)
    test -z "$dir"; and set dir /

    # git segment (empty outside a repo)
    set -l gitpart ''
    if command git rev-parse --git-dir >/dev/null 2>&1
        # branch name, or short hash when detached HEAD
        set -l branch (command git symbolic-ref --short -q HEAD 2>/dev/null)
        test -z "$branch"; and set branch (command git rev-parse --short HEAD 2>/dev/null)
        if test -n "$branch"
            set gitpart "$__rp_sep on$__rp_reset $__rp_gitb$__rp_git_icon $branch$__rp_reset"
            # stash count (if any)
            set -l stashes (command git stash list 2>/dev/null | count)
            if test $stashes -gt 0
                set gitpart "$gitpart $__rp_git$__rp_stash_icon $stashes$__rp_reset"
            end
        end
    end

    # NB: "$var""text" — a fish variable ref swallows trailing letters, so the
    # adjacent quotes keep each color escape flush against the text (no stray
    # spaces), matching the bash prompt exactly.
    printf '%s\n' "$__rp_user""root@$__rp_host$__rp_reset $__rp_sep""in$__rp_reset $__rp_path$dir$__rp_reset$gitpart"
    printf '%s' "$arrow""❯ $__rp_reset"
end