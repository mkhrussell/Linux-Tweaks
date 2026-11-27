# Linux Tweaks

Personal, manually-applied tweaks for my Linux machines.

Each tweak lives in its own directory and includes a short README plus any
scripts needed to apply it. Scripts are intentionally manual: no hooks, timers,
services, or automatic restarts are installed.

## Structure

```text
.
├── GDM/
│   ├── README.md      # GDM wallpaper + monitor layout guide
│   └── sync-gdm-wallpaper-with-desktop.sh    # manually sync desktop wallpaper/layout into GDM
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
