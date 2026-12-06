# CachyOS system fish config (vendor aliases, greeting, etc.) — only on CachyOS
if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

# Editor (only if nano is actually installed)
if command -q nano
    set -gx EDITOR nano
end

# Android SDK (only if it exists)
if test -d $HOME/Android/Sdk
    set -gx ANDROID_HOME $HOME/Android/Sdk
    fish_add_path $ANDROID_HOME/emulator
    fish_add_path $ANDROID_HOME/platform-tools
end

# Overwrite the greeting (also disables the fastfetch greeting that the
# CachyOS config may have set)
function fish_greeting
end

if status is-interactive
    # Zoxide (cd is zoxide-aware, z for jumping)
    if command -q zoxide
        zoxide init --cmd cd fish | source
    end

    # Oh My Posh (thecyberden theme — cool variant)
    if command -q oh-my-posh
        if test -f $HOME/.config/oh-my-posh/theme-fish.omp.json
            oh-my-posh init fish --config $HOME/.config/oh-my-posh/theme-fish.omp.json | source
        end
    end
end