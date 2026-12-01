// Headless multi-monitor smoke test for Search on Pointer.
//
// Run with: ./tests/run-multi-monitor-headless.sh
//
// This script runs in a throwaway GNOME Shell with two virtual monitors. It
// moves the virtual pointer between monitors and checks that the popup is
// positioned on the monitor containing the pointer.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Scripting from 'resource:///org/gnome/shell/ui/scripting.js';

const UUID = 'search-on-pointer@mkhrussell';

function assert(condition, message) {
    if (!condition)
        throw new Error(message);
}

async function waitFor(predicate, message, timeout = 5000) {
    const start = GLib.get_monotonic_time();

    while (!predicate()) {
        if ((GLib.get_monotonic_time() - start) / 1000 > timeout)
            throw new Error(message);

        await Scripting.sleep(50);
    }
}

function monitorContains(monitor, x, y, width, height) {
    return x >= monitor.x && y >= monitor.y &&
        x + width <= monitor.x + monitor.width &&
        y + height <= monitor.y + monitor.height;
}

export function init() {
}

export async function run() {
    await Scripting.sleep(4000);

    const extension = Main.extensionManager.lookup(UUID);
    assert(extension, `Extension ${UUID} was not found`);
    assert(extension.stateObj, `Extension is not active (state: ${extension.state})`);

    const state = extension.stateObj;
    const monitors = Main.layoutManager.monitors;
    assert(monitors.length >= 2,
        `Expected at least two monitors, found ${monitors.length}`);

    const backend = global.stage.get_context().get_backend();
    const seat = backend.get_default_seat();
    const pointer = seat.create_virtual_device(
        Clutter.InputDeviceType.POINTER_DEVICE);

    let time = GLib.get_monotonic_time();
    const movePointer = (x, y) => {
        time += 1000;
        pointer.notify_absolute_motion(time, x, y);
    };

    for (const monitor of monitors.slice(0, 2)) {
        const centerX = monitor.x + Math.floor(monitor.width / 2);
        const centerY = monitor.y + Math.floor(monitor.height / 2);

        movePointer(centerX, centerY);
        await Scripting.sleep(200);

        assert(Main.layoutManager.findMonitorForPoint(centerX, centerY) === monitor,
            `Pointer is not on the expected monitor ${monitor.index}`);

        if (!state._overlay.visible)
            state._toggle();

        await waitFor(() => state._overlay.visible,
            `Search box did not open on monitor ${monitor.index}`);

        const panelX = state._panel.x;
        const panelY = state._panel.y;
        const panelWidth = state._panel.width;
        const panelHeight = state._panel.height;

        assert(monitorContains(monitor, panelX, panelY, panelWidth, panelHeight),
            `Search panel is outside monitor ${monitor.index}: ` +
            `${panelX},${panelY} ${panelWidth}x${panelHeight}`);

        state._toggle();
        await waitFor(() => !state._overlay.visible,
            `Search box did not close on monitor ${monitor.index}`);
    }

    console.log('PASS: search box followed the pointer across two monitors');
}
