# GDM login screen: same monitor layout + wallpaper as your GNOME desktop

This folder contains a small, manually-run helper for CachyOS / GNOME 51 / GDM 51
that copies your **current desktop display arrangement** (monitor positions,
resolution, refresh rate, scaling, primary monitor) and your **current wallpaper**
into GDM, so the login screen matches your desktop.

- Script: [`sync-gdm-wallpaper-with-desktop.sh`](./sync-gdm-wallpaper-with-desktop.sh)
- Run it yourself after you change wallpaper or monitor layout. It does **not**
  install hooks, timers, or services, and it does **not** restart GDM.

Verified on this machine: CachyOS, GNOME Shell 51.1, GDM 51.2, Wayland,
user `kamrul`, two 4K displays (`DP-2` left, `DP-1` right/primary, logical
scale 1.5), desktop color scheme `prefer-dark`.

---

## Important: why dconf alone did not work

The first version of the script only wrote dconf wallpaper keys. The monitor
layout changed correctly, but the login screen stayed a solid dark grey. The
reason is GNOME Shell 51 itself:

- In `js/ui/layout.js`, `_updateBackgrounds()` returns early when
  `Main.sessionMode.isGreeter` is true. The greeter therefore **does not create
  any desktop background actors**.
- The login screen background comes from the CSS rule `#lockDialogGroup` inside
  `/usr/share/gnome-shell/gnome-shell-theme.gresource`. The stock rule is just
  `background-color: #222226;`.

So on GNOME 51 the GDM wallpaper must be embedded into a rebuilt GNOME Shell
theme gresource. The script now does that. The dconf keys are still written
because they help the **in-session** lock screen match, but they are not what
draws the GDM background.

---

## How GDM stores these settings

| Setting | Your GNOME session | GDM greeter |
|---|---|---|
| Monitor layout | `~/.config/monitors.xml` | `/etc/xdg/monitors.xml` **and** `/var/lib/gdm/seat*/config/monitors.xml` (legacy: `/var/lib/gdm/.config/monitors.xml`) |
| Login wallpaper | `org.gnome.desktop.background` (`picture-uri` / `picture-uri-dark`) | `#lockDialogGroup` CSS in `/usr/share/gnome-shell/gnome-shell-theme.gresource` |
| Lock-screen wallpaper | same dconf keys | dconf keys via `/etc/dconf/profile/gdm` (not used by the greeter background) |
| Image file | Usually under your home directory | Copied to `/usr/local/share/backgrounds/gdm-sync/` and embedded into the gresource |

Other details for this GDM version:

- GDM 50+ runs the greeter as a **dynamic per-seat user** (on this machine UID
  `60578`, home `/var/lib/gdm/seat0`). There is no normal `gdm` entry in
  `passwd`. The script detects the owner of `/var/lib/gdm/seat*/config` and uses
  that numeric UID/GID.
- GNOME Shell 51 chooses `picture-uri` or `picture-uri-dark` according to
  `org.gnome.desktop.interface color-scheme`. Since your desktop uses
  `prefer-dark`, the visible wallpaper comes from `picture-uri-dark`. The script
  detects this and copies that file.
- `/etc/dconf/profile/gdm` was **missing** on this machine. The script creates it
  with the upstream-recommended contents:
  ```
  user-db:user
  system-db:gdm
  file-db:/usr/share/gdm/greeter-dconf-defaults
  ```
  If a profile exists but lacks `system-db:gdm`, it is backed up first.
- `/etc/xdg/monitors.xml` is the global Mutter config: it also affects *new*
  GNOME user sessions, not only GDM. That is fine here because it is a copy of
  your own layout.

---

## Regular workflow

1. In GNOME, set things up the way you want:
   - **Settings → Displays**: monitor positions, primary display, resolution,
     refresh rate, scale.
   - **Settings → Appearance**: wallpaper.
   - On Wayland, make changes with GNOME Settings (not just `xrandr`), because
     GNOME writes `~/.config/monitors.xml` from Settings.
2. Open a terminal **inside your GNOME session** and run:
   ```bash
   cd /home/kamrul/Developer/GitHub/Linux-Tweaks/GDM
   ./sync-gdm-wallpaper-with-desktop.sh
   ```
   Enter your sudo password when prompted. Run it as your normal user, not via
   `sudo ./sync-gdm-wallpaper-with-desktop.sh`, otherwise `gsettings` would read root's settings.
3. **Log out or reboot** to see the result. GDM reads the theme and monitor
   files when it starts a greeter. The script deliberately does not restart GDM
   because that would kill your current session.

Preview what the script would use without changing anything:

```bash
./sync-gdm-wallpaper-with-desktop.sh --check
```

---

## Wallpaper layout on multiple monitors

`--check` prints the CSS size the script will use. Default mode is
`per-monitor`: it reads the primary monitor's `<mode>` and `<scale>` from
`~/.config/monitors.xml` and produces, for your current setup:

```
background-size: 2560px 1440px;
background-repeat: repeat;
background-position: 0px 0px;
```

The script also **pre-crops** the wallpaper to exactly `2560x1440` using
ffmpeg with `scale=...:force_original_aspect_ratio=increase,crop=...`, which is
the same "zoom" behavior GNOME Settings uses with `picture-options=zoom`: scale
to cover, then center-crop. This matters because a square wallpaper stretched
directly into a 16:9 CSS box looks distorted. The tile embedded in the theme is
therefore already the right shape.

The `0px 0px` anchor is also important: `center` offsets the repeating pattern
across the combined stage and produces "half + full + half" instead of one full
image per monitor.

### Spanned / dual-monitor wallpapers

If `org.gnome.desktop.background picture-options` is `spanned`, the script detects
it and automatically uses `span` mode. That embeds the original, uncropped image
with:

```
background-size: cover;
background-repeat: no-repeat;
```

`cover` applies to the whole combined stage, so one image spans both monitors.
This is optional. If the desktop is set to `zoom`, the script keeps the
`per-monitor` behavior above, which is the default and does not require any
Settings change.

`gnome-control-center` 51.2.1 on this machine does **not** expose a "Span"
control in the UI, even though the gsettings enum supports it. Set it directly:

```bash
gsettings set org.gnome.desktop.background picture-options spanned
```

If you select a combo XML whose `<options>` is `zoom`, GNOME resets this value
to `zoom`. Generate the combo with spanned options instead:

```bash
WALLPAPER_OPTIONS=spanned ./create-gnome-light-dark-wallpaper.sh BASE_NAME
```

or re-apply the gsettings command after selecting the wallpaper.

To go back to per-monitor behavior:

```bash
gsettings set org.gnome.desktop.background picture-options zoom
```

You can also force spanning for one GDM sync without changing gsettings:

```bash
GDM_WALLPAPER_MODE=span ./sync-gdm-wallpaper-with-desktop.sh
```

Mode source is printed by `--check` (`default`, `picture-options=spanned`, or
`GDM_WALLPAPER_MODE`) so you can see why a mode was chosen.

### Combo light/dark XML wallpapers

If `picture-uri` points at a GNOME wallpaper-list XML (the format generated by
`gnome-wallpaper/create-gnome-light-dark-wallpaper.sh`), the script resolves it
to the actual image before syncing:

- `prefer-dark` → `<filename-dark>`
- otherwise → `<filename>`

Relative image paths in the XML are resolved relative to the XML file. The GDM
login background itself is still a single static image embedded in the theme;
GDM does not switch between the light and dark variants at login time.

For manual control:

```bash
GDM_WALLPAPER_MODE=custom \
GDM_WALLPAPER_SIZE="3840px 2160px" \
GDM_WALLPAPER_REPEAT=no-repeat \
./sync-gdm-wallpaper-with-desktop.sh
```

---

## What the script does

1. Reads the wallpaper URI your desktop is actually showing (light/dark variant
   selected by `color-scheme`), plus `picture-options` and background colors.
2. Copies the original image to
   `/usr/local/share/backgrounds/gdm-sync/current-wallpaper.<ext>` with mode
   `644`. Old `current-wallpaper.*` files are removed.
3. Creates the wallpaper tile for the theme. In `per-monitor` (and `custom`)
   mode it first uses ffmpeg to scale-to-cover and center-crop the image to the
   computed logical monitor size, preserving the original aspect ratio. In
   `span` mode the original image is used unchanged.
4. Extracts the currently installed `gnome-shell-theme.gresource` into a temp
   dir, embeds the prepared tile, rewrites `#lockDialogGroup` in both
   `gnome-shell-dark.css` and `gnome-shell-light.css`, recompiles the gresource
   with `glib-compile-resources`, and installs it. The original gresource is
   saved once as `gnome-shell-theme-original.gresource`.
5. Writes the dconf keys (light/dark wallpaper, options and colors) into
   `/etc/dconf/db/gdm.d/20-gdm-sync` and runs `sudo dconf update`. Existing
   dconf profile/keyfiles are backed up if they need replacing.
6. Copies `~/.config/monitors.xml` to:
   - `/etc/xdg/monitors.xml` (backed up to `.bak` first),
   - every existing `/var/lib/gdm/seat*/config/monitors.xml`, owned by that
     directory's numeric UID/GID,
   - `/var/lib/gdm/.config/monitors.xml` if that legacy directory exists.

The temp theme directory is removed automatically.

---

## Verify

```bash
cd /home/kamrul/Developer/GitHub/Linux-Tweaks/GDM
./sync-gdm-wallpaper-with-desktop.sh --check

gresource list /usr/share/gnome-shell/gnome-shell-theme.gresource | grep gdm-wallpaper
gresource extract /usr/share/gnome-shell/gnome-shell-theme.gresource \
  /org/gnome/shell/theme/gnome-shell-dark.css | grep -A6 '#lockDialogGroup'

sudo env DCONF_PROFILE=gdm dconf dump /org/gnome/desktop/background/
ls -l /etc/xdg/monitors.xml /var/lib/gdm/seat0/config/monitors.xml
cat /etc/dconf/profile/gdm
```

Expected CSS extract:

```css
#lockDialogGroup {
  background-color: #222226;
  background-image: url("gdm-wallpaper.png");
  background-size: 2560px 1440px;
  background-repeat: repeat;
  background-position: 0px 0px;
}

# With GDM_WALLPAPER_MODE=span the image name keeps the original extension
# and the size/repeat lines become: cover / no-repeat.
```

## Apply without rebooting (optional)

Switch to a TTY (`Ctrl+Alt+F3`), log in, then run:

```bash
sudo systemctl restart gdm
```

Switch back with `Ctrl+Alt+F1` or `Ctrl+Alt+F2`. **Warning:** this terminates
your graphical session and any unsaved work. Logging out normally or rebooting
is safer.

---

## Troubleshooting

- **Login screen background is still solid grey**
  - Confirm the theme contains the image:
    `gresource list /usr/share/gnome-shell/gnome-shell-theme.gresource | grep gdm-wallpaper`.
  - Confirm the CSS was patched (verification command above).
  - If a GNOME Shell package update replaced the gresource, re-run
    `./sync-gdm-wallpaper-with-desktop.sh`. Updates overwrite the patched file.
  - Make sure the image format is supported by Glycin/St (PNG, JPG, JXL,
    WebP and similar work; an animated `.xml` slide show needs its referenced
    images too, so use a normal image file for the login screen).

- **Login screen keeps showing the previous wallpaper after you change it**
  - Older script versions created the new tile before extracting the old theme,
    so a stale `gdm-wallpaper.*` from the previous wallpaper could overwrite it.
    The current script extracts the theme first and deletes stale embedded
    wallpapers before adding the new one. Re-run it and log out.

- **Wallpaper shows "half + full + half" across the two monitors**
  - This was caused by `background-position: center` with repeating tiles. The
    current script uses `0px 0px` in `per-monitor` mode; re-run it and log out.

- **Wallpaper looks stretched or the wrong aspect ratio**
  - The current script pre-crops the image to the logical monitor size with
    ffmpeg before embedding it, matching GNOME's `zoom` setting. Re-run it.
  - If you want the original image uncropped, use
    `GDM_WALLPAPER_MODE=span ./sync-gdm-wallpaper-with-desktop.sh`; note that this spans both monitors
    instead of showing one image per monitor.

- **Wallpaper appears only on one monitor, or is cropped oddly**
  - Try `GDM_WALLPAPER_MODE=span ./sync-gdm-wallpaper-with-desktop.sh` for a single stretched image,
    or `custom` with an explicit size.
  - Check `~/.config/monitors.xml` has the correct `<scale>` and `<x>/<y>`
    offsets; the script derives the per-monitor size from it.

- **Login screen is on the wrong monitor / wrong resolution**
  - Confirm `~/.config/monitors.xml` exists and was written by GNOME Settings.
  - Run `./sync-gdm-wallpaper-with-desktop.sh` again after changing displays.
  - Check the per-seat copy is readable by the greeter:
    `stat -c '%u:%g %a %n' /var/lib/gdm/seat*/config/monitors.xml` should show
    the same UID as the config directory and mode `644`.
  - Check GDM logs: `journalctl -u gdm -b`.

- **Login UI is too small or too large**
  - The layout includes `<scale>1.5</scale>` from your desktop. That scale is
    intentional for a matching look. Change it in GNOME Settings → Displays and
    re-run the script if you want a different GDM scale.

---

## Revert to defaults

```bash
sudo cp -p /usr/share/gnome-shell/gnome-shell-theme-original.gresource \
           /usr/share/gnome-shell/gnome-shell-theme.gresource
sudo rm -f /etc/dconf/db/gdm.d/20-gdm-sync
sudo dconf update
sudo cp -p /etc/xdg/monitors.xml.bak /etc/xdg/monitors.xml   # if you made one
sudo rm -f /var/lib/gdm/seat*/config/monitors.xml
sudo rm -rf /usr/local/share/backgrounds/gdm-sync
```

Then log out or reboot. To fully restore the original dconf profile, copy back
the matching `/etc/dconf/profile/gdm.bak.<timestamp>` file and run
`sudo dconf update`.
