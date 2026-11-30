# Optional GTK 4 / libadwaita overrides

Libadwaita applications (Settings, Files, many GNOME apps) ignore `GTK_THEME`
on purpose. They follow the system `color-scheme` and `accent-color` instead.
These two stylesheets are optional per-app overrides that pull a few
libadwaita apps closer to Yaru's palette.

## Install

Copy one file to the application's ID, then restart the application:

```bash
mkdir -p ~/.config/gtk-4.0/apps
cp CachyYaru-dark.css ~/.config/gtk-4.0/apps/org.gnome.Nautilus.css
# or, for a light theme:
cp CachyYaru.css ~/.config/gtk-4.0/apps/org.gnome.Nautilus.css
```

Find an application's ID with `gtk4-launch` or from its `.desktop` file. To
remove the override, delete the copied file.

## Accent colours

The files use the default Yaru orange (`#e95420`). To match another CachyYaru
variant, replace both `accent_color` and `accent_bg_color` with its colour:

| Variant | Accent |
| ------- | ------ |
| default | `#e95420` |
| blue | `#0073e5` |
| magenta | `#b34cb3` |
| olive | `#4b8501` |
| prussiangreen | `#308280` |
| purple | `#7764d8` |
| red | `#da3450` |
| sage | `#657b69` |
| wartybrown | `#b39169` |
| yellow | `#c88800` |

For a system-wide libadwaita accent, set GNOME's accent to the closest
built-in value:

```bash
gsettings set org.gnome.desktop.interface accent-color 'orange'
```

These overrides are deliberately small: only colours are changed, widget
geometry and behavior remain upstream libadwaita's responsibility.
