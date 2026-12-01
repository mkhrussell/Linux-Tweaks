# Search on Pointer

A small GNOME Shell extension that opens a launcher-style search box on the
monitor under the mouse pointer.

Press **Alt+Space** (configurable) and type immediately. Only the search field
and its results are shown: there is no overview, workspace switcher, dash, or
app grid. Results come from GNOME's own search providers, so applications,
settings, files, calculator, and other installed providers behave as they do in
the overview.

- **Up/Down** selects a result, **Enter** opens it.
- **Esc** clears the query first; press it again to close.
- Clicking outside the box closes it.
- Pressing the shortcut while the box is open closes it.

## Requirements

- GNOME Shell 45–51
- Wayland or X11
- `gnome-extensions` and `glib-compile-schemas` (provided by GNOME Shell and
  GLib)

## Install

```bash
cd gnome-search-on-pointer
./install.sh
```

GNOME Shell only loads newly installed extensions at startup, so log out and
back in after the first install. The installer queues the extension to be
enabled automatically on the next login.

Check the result:

```bash
./install.sh --check
```

Then press **Alt+Space**.

## Configure the shortcut

Open the extension preferences:

```bash
gnome-extensions prefs search-on-pointer@mkhrussell
```

or use the Extensions app.

The shortcut uses the same accelerator syntax as GNOME keybindings, for example
`<Super>s` or `<Alt>space`. The preferences dialog can record a key combination
and also accepts typed accelerators as a fallback. Clearing the shortcut
disables it.

## Alt+Space conflicts with GNOME's window menu

GNOME uses **Alt+Space** for the focused window's menu
(`org.gnome.desktop.wm.keybindings activate-window-menu`). The extension
overrides that binding while it is enabled, so Alt+Space opens search instead of
the window menu.

If you want the window menu back, pick a different search shortcut. If you want
to free Alt+Space explicitly, run:

```bash
gsettings set org.gnome.desktop.wm.keybindings activate-window-menu "[]"
```

To restore the stock window-menu shortcut:

```bash
gsettings reset org.gnome.desktop.wm.keybindings activate-window-menu
```

## How it works

When the shortcut is pressed, the extension:

1. asks Mutter for the pointer position and finds the matching monitor,
2. shows a small overlay containing a search entry and results list, positioned
   on that monitor,
3. queries GNOME's application index and system actions, plus the remote search
   providers configured in `org.gnome.desktop.search-providers` (settings,
   files, calculator, …),
4. displays the combined results in the popup,
5. hides the popup when you press Esc, click outside, open the overview, or
   activate a result.

The overview is never opened, so workspaces and other monitors are left alone.

## Limitations

- The extension uses GNOME Shell's internal application search API and
  `RemoteSearch` module. A future GNOME Shell refactor may require updates.
- Remote providers are separate D-Bus services. If one is not running yet, its
  results can be missing from the first search while it starts.
- This is a deliberately flat list. Providers that normally display a grid in
  the overview (for example a calculator or an app store) are shown as list
  rows instead.
- The extension only operates in the regular user session, not on the lock
  screen or GDM.
- Disabling the extension after it has overridden Alt+Space may leave the
  window-menu binding unset until the next login.

## Test with a throwaway shell

A headless smoke test runs the extension in a temporary GNOME Shell without
touching your real installation:

```bash
./tests/run-headless.sh
```

It checks that the extension loads, opens the standalone search box on the
pointer monitor without opening the overview, focuses the entry, finds results,
handles keyboard navigation, activates the selected result, and closes cleanly.

A second test starts a throwaway shell with two virtual monitors and checks that
the popup follows the pointer between them:

```bash
./tests/run-multi-monitor-headless.sh
```

## Uninstall

```bash
./install.sh --uninstall
```

Log out and back in to unload it from the running shell.
