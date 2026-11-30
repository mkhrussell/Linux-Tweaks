# Upstream sources and provenance

All theme, icon, shell and cursor assets under `themes/` and `icons/` are
unmodified copies of the official Ubuntu 26.04 LTS Yaru theme packages, apart
from the renames described below.

## Packages

| Package | Version | SHA-256 | URL |
| ------- | ------- | ------- | --- |
| `yaru-theme-gtk` | 26.04.5.1ubuntu | `e66576554ab66d6c6bcd3a86ce1ab9347c861907f81fd89df927bd1c326a7225` | https://archive.ubuntu.com/ubuntu/pool/main/y/yaru-theme/yaru-theme-gtk_26.04.5.1ubuntu_all.deb |
| `yaru-theme-gnome-shell` | 26.04.5.1ubuntu | `55131b0a1fd8408cbd6bf24fc27bce8e33071cc4894c215b87e5c3f16c06f4b8` | https://archive.ubuntu.com/ubuntu/pool/main/y/yaru-theme/yaru-theme-gnome-shell_26.04.5.1ubuntu_all.deb |
| `yaru-theme-icon` | 26.04.5.1ubuntu | `d0269daa895d85a72948995497a0848ab3bd6138df59b52c21a814ccf4c7b0a6` | https://archive.ubuntu.com/ubuntu/pool/main/y/yaru-theme/yaru-theme-icon_26.04.5.1ubuntu_all.deb |

Upstream project: https://github.com/ubuntu/yaru (tag `26.04.5.1ubuntu`,
commit `f01c3e9a257296242806f8e0c5d4a660516f2181`).

The shell package installs `usr/share/themes/Yaru/gnome-shell` as a symlink to
`usr/share/gnome-shell/theme/Yaru`; the symlink is dereferenced when vendoring
so the themes are self-contained. The two `*.gresource` bundles in that folder
are omitted: the User Themes extension loads plain CSS from the theme folder
and GNOME Shell already provides the `resource:///org/gnome/shell/theme/`
assets referenced by the stylesheet.

The two Dash to Dock highlight assets in `themes/*/gnome-shell/media/` come
from CachyOS's installed `dash-to-dock` extension (`highlight_stacked_bg.svg`
and `highlight_stacked_bg_h.svg`). They satisfy relative `url()` references in
the upstream Yaru shell stylesheet.

## Renames and metadata edits

- `Yaru*` folder names become `CachyYaru*`, with the same accent and
  light/dark suffix.
- `[Desktop Entry] Name`, `GtkTheme`, `IconTheme`, `CursorTheme` and
  `MetacityTheme` keys in `index.theme` are renamed to match the new folders.
- Icon theme `Name=` and `Inherits=` entries that refer to Yaru are renamed to
  the matching `CachyYaru*` folder; other parents (`Humanity`, `hicolor`) are
  unchanged.
- The upstream `X-Yaru-*` metadata keys in `index.theme` are preserved as
  provenance information.
- GTK CSS and `gtk.gresource` files are **not** rewritten: their internal
  `resource:///com/ubuntu/themes/...` paths are self-contained and continue to
  resolve correctly from a renamed folder.

## Rebuilding from scratch

```bash
mkdir -p /tmp/yaru && cd /tmp/yaru
for pkg in yaru-theme-gtk yaru-theme-gnome-shell yaru-theme-icon; do
  curl -fsSLO "https://archive.ubuntu.com/ubuntu/pool/main/y/yaru-theme/${pkg}_26.04.5.1ubuntu_all.deb"
  mkdir -p "$pkg"
  ar p "${pkg}_26.04.5.1ubuntu_all.deb" data.tar.zst | tar --zstd -xf - -C "$pkg"
done
```

## Licence

The upstream Debian copyright file is included verbatim as
[`LICENSES/yaru-copyright`](LICENSES/yaru-copyright). The GTK and Shell theme
code is GPL-3.0+ / LGPL-2.1 (see the file for per-file details); Yaru icons are
CC BY-SA 4.0. Renaming folders and metadata does not change those licences.
The install script in this directory is MIT licensed.
