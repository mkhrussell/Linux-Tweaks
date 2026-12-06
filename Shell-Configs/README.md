# Shell-Configs — matching fish + bash shells, plus root prompts

One-shot installer for a consistent shell environment across **fish** and
**bash**: Oh My Posh (`thecyberden` theme) prompts, synced environment
variables, colour aliases, zoxide + yazi helpers — plus spaceship-style root
prompts that run **without** Oh My Posh (pure bash / pure fish).

Everything is user-owned (dotfiles + `~/.config`). The only optional
system-side piece is the root setup, which runs via `sudo` and only touches
`/root`.

## Usage

```bash
cd Shell-Configs
bash install.sh --check     # read-only: what is installed / missing
bash install.sh             # install user config, then ask about root prompts
bash install.sh --user-only # user config only (never runs sudo)
bash install.sh --with-root # user config + root prompts (asks for sudo)
```

Open a new terminal afterwards (or `exec bash` / `exec fish`). Existing files
are backed up as `<name>.bak.<timestamp>` before being replaced, so every step
is reversible and re-running the installer is safe.

## What gets installed

| Bundle file                                  | Destination                                |
| -------------------------------------------- | ------------------------------------------ |
| `files/bash/bashrc`                          | `~/.bashrc`                                |
| `files/bash/bash_profile`                    | `~/.bash_profile`                          |
| `files/oh-my-posh/theme-fish.omp.json`       | `~/.config/oh-my-posh/theme-fish.omp.json` |
| `files/oh-my-posh/theme-bash.omp.json`       | `~/.config/oh-my-posh/theme-bash.omp.json` |
| `files/fish/config.fish`                     | `~/.config/fish/config.fish`               |
| `files/fish/functions/y.fish`                | `~/.config/fish/functions/y.fish`          |

Root setup (`root-setup.sh`, run via sudo — also usable standalone):

| Bundle file                        | Destination                                             |
| ---------------------------------- | ------------------------------------------------------- |
| `files/bash/root-prompt.sh`        | `/root/.config/bash/root-prompt.sh` (sourced from `/root/.bashrc`) |
| `files/bash/root-prompt.fish`      | `/root/.config/fish/functions/fish_prompt.fish` + `fish_greeting.fish` |

`root-setup.sh` also adds `--color=auto` aliases for root's **real** `ls` /
`grep` tools to `/root/.bashrc` (colour only — no eza, no behaviour change;
`--color=auto` stays colourless when piped), and creates `/root/.bash_profile`
only if root has no login-init file at all.

## What the config provides

- **Prompts**: Oh My Posh `thecyberden` in both shells — cool palette for
  fish (`theme-fish.omp.json`), warm orange for bash (`theme-bash.omp.json`);
  no right-side prompt. Root gets a spaceship-style prompt in both bash and
  fish showing `root@hostname`, exit-coloured `❯`, folder-style path and a git
  segment (branch + stash count).
- **Listings**: `ls` → eza with colour + Nerd Font icons when eza is
  installed; otherwise plain GNU `ls --color=auto` (coreutils colourises from
  built-in defaults — no `LS_COLORS` needed). `grep`/`egrep`/`fgrep`/`dir`/
  `vdir` get `--color=auto`.
- **Environment**: `EDITOR`, `HISTCONTROL=erasedups`, `/etc/profile.d/*.sh`
  sourcing for non-login bash shells, `~/.local/bin` on `PATH`.
- **Tools**: zoxide (`cd` is zoxide-aware), yazi `y` helper (cd to the last
  directory after yazi exits) in both shells.

## Portability: everything machine-specific is guarded

The configs activate distro/machine-specific pieces only where they exist, so
the installer runs unchanged on any Linux system:

| Piece                                   | Guard                                  |
| --------------------------------------- | -------------------------------------- |
| CachyOS vendor fish config              | sourced only if the file exists        |
| pacman / CachyOS aliases (`update`, `mirror`, `cleanup`, `gitpkg`, `apt`) | only if `pacman` / `cachyos-rate-mirrors` exists |
| `hw`, `big`, `rip`, `jctl`, `tb` aliases | only if `hwinfo` / `expac` / `journalctl` / `nc` exists |
| `ANDROID_HOME` + its `PATH` entries     | only if `~/Android/Sdk` exists         |
| bat-based `MANPAGER`                    | only if `bat` is installed             |
| eza listings                            | eza if installed, GNU `ls --color=auto` fallback otherwise |
| Oh My Posh / zoxide / yazi inits        | each runs only if the tool (and theme) exists |

`oh-my-posh` itself is the one thing the installer downloads (official
installer into `~/.local/bin`, network required) — but only when it is missing,
and a failure there is a warning, not an error (prompts fall back to plain
`PS1`).

## Requirements

- `bash` (always); `fish` optional — its config is skipped when fish is absent
- A **Nerd Font** terminal for the prompt glyphs (the installer checks and
  reports missing Nerd Fonts in `--check`)
- Optional tools for the extra pieces: `oh-my-posh` (auto-installed),
  `zoxide`, `eza`, `yazi`, `bat`

## Uninstall / rollback

Restore any file from its timestamped backup:

```bash
mv ~/.bashrc.bak.<timestamp> ~/.bashrc
```

For root: remove `/root/.config/bash/root-prompt.sh`, the source +
`# >>> root color aliases >>>` block from `/root/.bashrc`, and
`/root/.config/fish/functions/fish_prompt.fish` + `fish_greeting.fish`.