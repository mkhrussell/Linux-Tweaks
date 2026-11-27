# GNOME light/dark wallpaper combos

GNOME can store two wallpaper variants in one wallpaper-list XML file. Settings
shows a single wallpaper entry, and the desktop automatically uses the light or
dark image according to `org.gnome.desktop.interface color-scheme`.

The stock GNOME wallpapers use this format. For example,
`/usr/share/gnome-background-properties/balls.xml`:

```xml
<?xml version="1.0"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>Balls</name>
    <filename>/usr/share/backgrounds/gnome/balls-l.jxl</filename>
    <filename-dark>/usr/share/backgrounds/gnome/balls-d.jxl</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#3C3635</pcolor>
    <scolor>#E4DAC4</scolor>
  </wallpaper>
</wallpapers>
```

This folder contains a helper that generates that XML from two images you
already have.

## Naming convention

Put both images in the same directory and run the script from that directory:

```text
my-wallpaper_light.jxl
my-wallpaper_dark.jxl
```

Then pass only the base name:

```bash
./create-gnome-light-dark-wallpaper.sh my-wallpaper
```

Requirements:

- Exactly one `_light.<ext>` and one `_dark.<ext>` file for the given base name.
- Both images must have the same extension.
- Both files must be detected by `file --mime-type` as images.
- The base name may contain letters, digits, `_`, `.` and `-`, and must start
  with a letter or digit.

The destination is chosen **before** the XML is written, so `<filename>` and
`<filename-dark>` always point at the final image locations.

## Interactive location choice

| Choice | Images copied to | XML written to |
|---|---|---|
| `1` — system | `/usr/share/backgrounds/` | `/usr/share/gnome-background-properties/` |
| `2` — user | `~/.local/share/backgrounds/` | `~/.local/share/gnome-background-properties/` |
| `3` — none | stay in the current directory | current directory |

For choices `1` and `2`, the images are copied directly into the selected
backgrounds directory as `BASE_light.EXT` and `BASE_dark.EXT`, and the generated
XML points at those absolute paths. System install asks for sudo; user install
does not. No leftover local XML is created unless you choose `3`.

## Usage

```bash
cd /home/kamrul/Developer/GitHub/Linux-Tweaks/gnome-wallpaper
cp /path/to/images/my-wallpaper_light.jxl .
cp /path/to/images/my-wallpaper_dark.jxl .
./create-gnome-light-dark-wallpaper.sh my-wallpaper
```

Then select the generated name in **Settings → Appearance → Background**. If it
does not appear immediately, close and reopen Settings.

If you explicitly want the image to cover both screens as one spanned image,
generate it with:

```bash
WALLPAPER_OPTIONS=spanned ./create-gnome-light-dark-wallpaper.sh BASE_NAME
```

Your `gnome-control-center` 51.2.1 does not expose a "Span" toggle in the UI, so
`set picture-options` with gsettings if you need to change an existing combo:

```bash
gsettings set org.gnome.desktop.background picture-options spanned
```

Preview help with:

```bash
./create-gnome-light-dark-wallpaper.sh --help
```

## Metadata overrides

By default the display name in Settings is the base name with `_`/`-` changed to
spaces and title-cased (`my-wallpaper` → `My Wallpaper`). Override it with
environment variables if needed:

```bash
WALLPAPER_NAME="Celestial Abstract" \
WALLPAPER_OPTIONS=zoom \
WALLPAPER_SHADE_TYPE=solid \
WALLPAPER_PCOLOR='#3C3635' \
WALLPAPER_SCOLOR='#E4DAC4' \
./create-gnome-light-dark-wallpaper.sh celestial
```

Defaults:

```text
WALLPAPER_OPTIONS=zoom
WALLPAPER_SHADE_TYPE=solid
WALLPAPER_PCOLOR=#000000
WALLPAPER_SCOLOR=#ffffff
```

## Safety

- Existing XML files or destination images are never overwritten without
  confirmation.
- Replaced files are backed up as `NAME.bak.TIMESTAMP-PID`.
- The script does not change your current wallpaper, restart GNOME Shell, or
  install hooks/services/timers.

## Remove an installed combo

User install:

```bash
rm -f ~/.local/share/gnome-background-properties/my-wallpaper.xml
rm -f ~/.local/share/backgrounds/my-wallpaper_light.jxl
rm -f ~/.local/share/backgrounds/my-wallpaper_dark.jxl
```

System install:

```bash
sudo rm -f /usr/share/gnome-background-properties/my-wallpaper.xml
sudo rm -f /usr/share/backgrounds/my-wallpaper_light.jxl
sudo rm -f /usr/share/backgrounds/my-wallpaper_dark.jxl
```

Close and reopen Settings after removal.
