# CachyYaru — Ubuntu 26.04 Yaru themes for CachyOS GNOME

`CachyYaru` is a rebranded, user-installable copy of the official Ubuntu 26.04
Yaru theme suite. It brings the Yaru look to CachyOS GNOME (tested against
GNOME Shell 51.1, GTK 3.24 and GTK 4.24) without needing Ubuntu packages,
Meson or a Sass toolchain: the finished assets come straight from the signed
Ubuntu packages.

## What is included

Every colour shipped by `yaru-theme 26.04.5.1ubuntu`, in both light and dark
variants:

| Accent | Light theme | Dark theme | Matching icon theme |
| ------ | ----------- | ---------- | ------------------- |
| Orange (default) | `CachyYaru` | `CachyYaru-dark` | `CachyYaru` / `CachyYaru-dark` |
| Blue | `CachyYaru-blue` | `CachyYaru-blue-dark` | `CachyYaru-blue` / `CachyYaru-blue-dark` |
| Magenta | `CachyYaru-magenta` | `CachyYaru-magenta-dark` | `CachyYaru-magenta` / `CachyYaru-magenta-dark` |
| Olive | `CachyYaru-olive` | `CachyYaru-olive-dark` | `CachyYaru-olive` / `CachyYaru-olive-dark` |
| Prussian green | `CachyYaru-prussiangreen` | `CachyYaru-prussiangreen-dark` | `CachyYaru-prussiangreen` / `CachyYaru-prussiangreen-dark` |
| Purple | `CachyYaru-purple` | `CachyYaru-purple-dark` | `CachyYaru-purple` / `CachyYaru-purple-dark` |
| Red | `CachyYaru-red` | `CachyYaru-red-dark` | `CachyYaru-red` / `CachyYaru-red-dark` |
| Sage | `CachyYaru-sage` | `CachyYaru-sage-dark` | `CachyYaru-sage` / `CachyYaru-sage-dark` |
| Warty brown | `CachyYaru-wartybrown` | `CachyYaru-wartybrown-dark` | `CachyYaru-wartybrown` / `CachyYaru-wartybrown-dark` |
| Yellow | `CachyYaru-yellow` | `CachyYaru-yellow-dark` | `CachyYaru-yellow` / `CachyYaru-yellow-dark` |

The upstream source lists `bark` and `viridian` as optional build-time accents,
but Ubuntu 26.04 does not ship them in `yaru-theme-gtk`, so they are not
included here.

Each theme folder contains the upstream GTK 3 and GTK 4 assets, a GNOME Shell
stylesheet, and the theme metadata pointing at the matching icon and cursor
theme. The upstream GTK 2, Metacity and Xfwm4 assets are kept as well, since
they add very little size and are handy for legacy applications.

## Install

From this directory:

```bash
./install.sh --list
./install.sh CachyYaru CachyYaru-dark
```

`install.sh` copies the selected theme folders into `~/.themes` and the
matching icon folders into `~/.local/share/icons`. Use `--all` to install
everything and `--uninstall` to remove only the themes installed from here.
Nothing is changed outside your home directory.

Then select the theme in GNOME Tweaks, or set it directly:

```bash
gsettings set org.gnome.desktop.interface gtk-theme 'CachyYaru-dark'
gsettings set org.gnome.desktop.interface icon-theme 'CachyYaru-dark'
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
```

Match `color-scheme` to the variant: `prefer-dark` for `-dark` themes,
`default` for light themes. Yaru's GTK 3 theme also honours
`gtk-application-prefer-dark-theme` in `~/.config/gtk-3.0/settings.ini`.

### GNOME Shell theme

The shell stylesheet needs the **User Themes** extension (part of
`gnome-shell-extensions` on CachyOS):

```bash
sudo pacman -S gnome-shell-extensions
gnome-extensions enable user-theme@gnome-shell-extensions.gcampax.github.com
gsettings set org.gnome.shell.extensions.user-theme name 'CachyYaru-dark'
```

Log out and back in for the shell theme to load fully. The Ubuntu 26.04
stylesheet was written for GNOME Shell 50; GNOME Shell 51 loads it through the
same `gnome-shell/gnome-shell.css` path, but small visual differences are
possible. See `COMPATIBILITY.md`.

### GTK 4 / libadwaita

GTK 4 applications that still honour `GTK_THEME` will pick up `gtk-4.0` from
these themes. Libadwaita applications intentionally ignore GTK themes; they
follow `color-scheme` and the GNOME accent colour. `gtk4-overrides/` contains
an opt-in stylesheet that can be copied into
`~/.config/gtk-4.0/apps/<application-id>.css` for applications you want to
tint towards Yaru.

## Repository layout

```text
Gnome-Themes/
├── README.md            this file
├── SOURCES.md           upstream versions, hashes and licence notes
├── COMPATIBILITY.md     GNOME 51 notes and known limitations
├── LICENSES/            upstream Debian copyright/licence text
├── install.sh           user-level installer
├── gtk4-overrides/      optional libadwaita app override
├── themes/              20 ready-to-install GTK + Shell theme folders
└── icons/               20 ready-to-install icon/cursor theme folders
```

## Provenance and licence

Built from the official Ubuntu 26.04 packages; no assets were rewritten. See
[`SOURCES.md`](SOURCES.md) for exact URLs, checksums and licences.
