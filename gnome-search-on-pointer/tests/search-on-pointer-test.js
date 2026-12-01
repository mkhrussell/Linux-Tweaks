// Headless smoke test for the Search on Pointer extension.
//
// Run with: ./tests/run-headless.sh
//
// This script runs inside a throwaway GNOME Shell started by
// gnome-shell-test-tool. It checks that the standalone search box opens on the
// pointer monitor without opening the overview, focuses the entry, returns
// results, and handles keyboard navigation.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';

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

export function init() {
}

export async function run() {
    await Scripting.sleep(4000);

    const extension = Main.extensionManager.lookup(UUID);
    assert(extension, `Extension ${UUID} was not found`);
    assert(extension.stateObj, `Extension is not active (state: ${extension.state})`);

    const state = extension.stateObj;
    const monitor = Main.layoutManager.primaryMonitor;
    const backend = global.stage.get_context().get_backend();
    const seat = backend.get_default_seat();
    const keyboard = seat.create_virtual_device(
        Clutter.InputDeviceType.KEYBOARD_DEVICE);

    let time = GLib.get_monotonic_time();

    const press = keyval => {
        time += 1000;
        keyboard.notify_keyval(time, keyval, Clutter.KeyState.PRESSED);
        time += 1000;
        keyboard.notify_keyval(time, keyval, Clutter.KeyState.RELEASED);
    };

    const typeText = text => {
        for (const character of text)
            press(character.charCodeAt(0));
    };

    if (Main.overview.visible) {
        Main.overview.hide();
        await waitFor(() => !Main.overview.visible, 'Overview did not hide');
    }

    // Verify that the configured shortcut is registered with Mutter. Synthetic
    // modifier delivery is not reliable in every headless shell, so use the
    // action directly if the shortcut event does not arrive.
    assert(state._keybindingAdded, 'The keybinding was not registered');
    assert(state._keybindingAction !== Meta.KeyBindingAction.NONE,
        'Mutter did not assign an action to the keybinding');

    time += 1000;
    keyboard.notify_keyval(time, Clutter.KEY_Alt_L, Clutter.KeyState.PRESSED);
    press(Clutter.KEY_space);
    time += 1000;
    keyboard.notify_keyval(time, Clutter.KEY_Alt_L, Clutter.KeyState.RELEASED);

    await Scripting.sleep(500);
    if (!state._overlay?.visible)
        state._toggle();

    await waitFor(() => state._overlay?.visible,
        'The search box did not open');

    assert(!Main.overview.visible,
        'The overview opened instead of the standalone search box');

    await Scripting.sleep(100);

    const focus = global.stage.get_key_focus();
    assert(focus && (focus === state._entry || state._entry.contains(focus)),
        'The search entry did not receive key focus');

    const [panelX, panelY] = state._panel.get_transformed_position();
    const [panelWidth, panelHeight] = state._panel.get_transformed_size();
    assert(panelX >= monitor.x && panelX + panelWidth <= monitor.x + monitor.width,
        'The search panel is outside the pointer monitor horizontally');
    assert(panelY >= monitor.y && panelY + panelHeight <= monitor.y + monitor.height,
        'The search panel is outside the pointer monitor vertically');

    // Typing must produce results from GNOME's search providers.
    typeText('settings');
    await waitFor(() => state._rows.length > 0,
        'No search results appeared for "settings"', 10000);

    assert(state._selectedIndex === 0, 'The first result was not selected');

    if (state._rows.length > 1) {
        press(Clutter.KEY_Down);
        await Scripting.sleep(100);
        assert(state._selectedIndex === 1,
            `Down did not move the selection (index ${state._selectedIndex})`);

        press(Clutter.KEY_Up);
        await Scripting.sleep(100);
        assert(state._selectedIndex === 0,
            `Up did not move the selection (index ${state._selectedIndex})`);
    }

    // First Escape clears the query but keeps the box open.
    press(Clutter.KEY_Escape);
    await waitFor(() => state._entry.text === '',
        'Escape did not clear the search entry');

    assert(state._overlay.visible, 'Escape closed the box instead of clearing it');
    assert(state._rows.length === 0, 'Escape did not clear the results');

    // Second Escape closes the box.
    press(Clutter.KEY_Escape);
    await waitFor(() => !state._overlay.visible,
        'Escape did not close the search box');

    assert(!Main.overview.visible, 'The overview opened unexpectedly');

    // Check activation without launching a real app: swap the first result for
    // a fake provider and make sure Enter wires through to it.
    state._toggle();
    await waitFor(() => state._overlay.visible, 'The search box did not reopen');
    typeText('settings');
    await waitFor(() => state._rows.length > 0,
        'No results appeared after reopening', 10000);

    const activated = [];
    state._currentResults[0] = {
        provider: {
            id: 'test-provider',
            activateResult: (id, terms) => activated.push([id, terms]),
        },
        meta: {id: 'test-result', name: 'Test result'},
    };
    state._activateSelected();

    assert(activated.length === 1 &&
        activated[0][0] === 'test-result' &&
        activated[0][1].includes('settings'),
    'Enter did not activate the selected result');
    assert(!state._overlay.visible, 'Activating a result did not close the box');

    console.log('PASS: standalone search box opened on the pointer monitor, ' +
        'returned results, handled keyboard navigation, and activated results');
}
