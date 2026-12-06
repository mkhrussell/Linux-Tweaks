# Linux Tweaks

Personal, manually-applied tweaks for my Linux machines.

Each tweak lives in its own directory and includes a short README plus any
scripts needed to apply it. Scripts are intentionally manual: no hooks, timers,
services, or automatic restarts are installed.

## Structure

```text
.
├── GDM/
│   ├── README.md
│   └── sync-gdm-wallpaper-with-desktop.sh
├── Gnome-Themes/
│   ├── README.md
│   ├── SOURCES.md
│   ├── COMPATIBILITY.md
│   ├── install.sh
│   ├── themes/
│   ├── icons/
│   └── gtk4-overrides/
├── gnome-search-on-pointer/
│   ├── README.md
│   ├── install.sh
│   ├── extension.js
│   ├── prefs.js
│   ├── metadata.json
│   ├── schemas/
│   └── tests/
├── gnome-wallpaper/
│   ├── README.md
│   └── create-gnome-light-dark-wallpaper.sh
├── Shell-Configs/
│   ├── README.md
│   ├── install.sh
│   ├── root-setup.sh
│   └── files/
└── README.md
```

## Tweaks

### GDM — login wallpaper and monitor layout

[`GDM/README.md`](GDM/README.md) documents how to make the GDM login screen use
the same wallpaper and monitor arrangement as the GNOME desktop.

Run from a terminal inside your GNOME session:

```bash
cd GDM
./sync-gdm-wallpaper-with-desktop.sh --check
./sync-gdm-wallpaper-with-desktop.sh
```

Then log out or reboot to see the result. The script does not restart GDM.

### gnome-search-on-pointer — GNOME search on the pointer's monitor

[`gnome-search-on-pointer/README.md`](gnome-search-on-pointer/README.md)
documents a GNOME Shell extension that opens a launcher-style search box on the
monitor under the mouse pointer, without showing the overview or workspaces.
The default shortcut is **Alt+Space** and is configurable in the extension
preferences.

```bash
cd gnome-search-on-pointer
./install.sh
./install.sh --check
```

Log out and back in after the first install so GNOME Shell loads the extension.

### gnome-wallpaper — light/dark wallpaper combos

[`gnome-wallpaper/README.md`](gnome-wallpaper/README.md) explains GNOME's
light/dark wallpaper XML format and includes a generator script.

Given `my-wallpaper_light.jxl` and `my-wallpaper_dark.jxl` in the current
folder:

```bash
cd gnome-wallpaper
./create-gnome-light-dark-wallpaper.sh my-wallpaper
```

The script asks whether to install the combo into the user or system wallpaper
list, or leave it in the current folder.

### Gnome-Themes — Ubuntu 26.04 Yaru themes for CachyOS

[`Gnome-Themes/README.md`](Gnome-Themes/README.md) documents `CachyYaru`, a
user-installable port of Ubuntu 26.04's Yaru GTK, GNOME Shell and icon themes
for CachyOS GNOME 51. Twenty variants (ten accents × light/dark) are included.

```bash
cd Gnome-Themes
./install.sh --list
./install.sh --all
./install.sh --apply CachyYaru-dark
```

The installer only writes into your home directory. See
[`Gnome-Themes/COMPATIBILITY.md`](Gnome-Themes/COMPATIBILITY.md) for the GNOME
Shell and libadwaita caveats.

### Shell-Configs — matching fish + bash shells and root prompts

[`Shell-Configs/README.md`](Shell-Configs/README.md) documents a one-shot
installer for a consistent shell environment: Oh My Posh (thecyberden theme)
prompts in fish and bash, synced env, colour aliases, zoxide + yazi helpers,
and spaceship-style root prompts that run without Oh My Posh.

```bash
cd Shell-Configs
bash install.sh --check
bash install.sh
```

Existing files are backed up as `.bak.<timestamp>` before being replaced.
Distro-specific pieces (CachyOS config, pacman aliases, Android SDK, bat, eza)
activate only where the tool exists, so the installer runs on any Linux
system. The optional root setup runs via sudo and only touches `/root`.
