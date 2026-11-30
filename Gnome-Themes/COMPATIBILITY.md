# Compatibility notes (CachyOS GNOME 51)

Verified locally against GNOME Shell 51.1, GTK 3.24.52, GTK 4.24.2 and
libadwaita 1.10.0.

## GNOME Shell

- The User Themes extension on Shell 51 still loads a user theme from
  `<theme>/gnome-shell/gnome-shell.css` (checked in the extension's `51.0`
  source), which is where this port places the upstream Yaru stylesheet.
- Ubuntu 26.04's Yaru shell theme targets GNOME Shell 50. Shell 51 splits its
  built-in CSS into light/dark files, but the user-theme lookup path is
  unchanged. Expect minor visual differences where Shell 51 changed style
  classes; the theme will not break the session because unknown CSS selectors
  are simply ignored.
- A full logout/login is recommended after changing the shell theme. GNOME
  Shell does not hot-reload every stylesheet change.
- GDM is deliberately untouched: changing the login theme requires replacing
  the system `gnome-shell-theme.gresource`, which this user-level port avoids.

## GTK 3 / GTK 2

- GTK 3 themes are fully supported. `gtk.css` imports the bundled gresource,
  so renaming the theme folder does not break asset lookups.
- GTK 2, Metacity and Xfwm4 assets are included from the upstream package but
  are not required for GNOME Wayland sessions.

## GTK 4 / libadwaita

- Plain GTK 4 applications honour `GTK_THEME` and use the bundled `gtk-4.0`
  assets.
- Libadwaita applications ignore GTK themes by design. They follow
  `org.gnome.desktop.interface color-scheme` and the GNOME accent colour. Use
  the stylesheet in `gtk4-overrides/` as an opt-in per-app override if needed.

## Icons and cursors

- Icon themes inherit from `Humanity,hicolor` as upstream does. `hicolor` is
  always present; installing `humanity-icons` (AUR) is optional and only fills
  in icons that Yaru itself does not provide.
- Cursors are bundled in the base `CachyYaru` icon theme and selected through
  `CursorTheme` in each theme's `index.theme`.

## Not included

- Upstream `bark` and `viridian` accents (not shipped in the Ubuntu 26.04
  binary theme package).
- HiDPI-only GTK themes (`Yaru-hdpi`, `Yaru-xhdpi`, etc.), since GTK scales the
  standard assets automatically.
- Sounds and Cinnamon/Unity/Xfce-specific themes.
