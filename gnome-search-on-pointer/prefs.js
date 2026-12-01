import Adw from 'gi://Adw';
import Gdk from 'gi://Gdk';
import GObject from 'gi://GObject';
import Gtk from 'gi://Gtk';

import {
    ExtensionPreferences,
    gettext as _,
} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

const KEYBINDING = 'toggle-search';

const MODIFIER_KEYVALS = new Set([
    Gdk.KEY_Shift_L, Gdk.KEY_Shift_R,
    Gdk.KEY_Control_L, Gdk.KEY_Control_R,
    Gdk.KEY_Alt_L, Gdk.KEY_Alt_R,
    Gdk.KEY_Meta_L, Gdk.KEY_Meta_R,
    Gdk.KEY_Super_L, Gdk.KEY_Super_R,
    Gdk.KEY_Caps_Lock, Gdk.KEY_Num_Lock,
]);

function isFunctionKey(keyval) {
    return keyval >= Gdk.KEY_F1 && keyval <= Gdk.KEY_F35;
}

function normalizeAccelerator(text) {
    if (!text)
        return '';

    const [success, keyval, mods] = Gtk.accelerator_parse(text);
    if (!success || !keyval || !Gtk.accelerator_valid(keyval, mods))
        return null;

    if (!mods && !isFunctionKey(keyval))
        return null;

    return Gtk.accelerator_name(keyval, mods);
}

class ShortcutDialog extends Adw.Window {
    static {
        GObject.registerClass(this);
    }

    constructor(parent, accelerator, onApply) {
        super({
            transient_for: parent,
            modal: true,
            title: _('Set Shortcut'),
            default_width: 420,
            resizable: false,
        });

        this._onApply = onApply;
        this._accelerator = accelerator;

        const box = new Gtk.Box({
            orientation: Gtk.Orientation.VERTICAL,
            spacing: 12,
            margin_top: 24,
            margin_bottom: 24,
            margin_start: 24,
            margin_end: 24,
        });

        box.append(new Gtk.Label({
            label: _('Press the new shortcut'),
            css_classes: ['title-4'],
        }));

        this._preview = new Gtk.ShortcutLabel({
            accelerator,
            halign: Gtk.Align.CENTER,
            margin_top: 6,
            margin_bottom: 6,
        });
        box.append(this._preview);

        this._entry = new Gtk.Entry({
            text: accelerator,
            placeholder_text: '<Alt>space',
            halign: Gtk.Align.CENTER,
        });
        this._entry.connect('changed', () => this._updatePreview());
        box.append(this._entry);

        this._error = new Gtk.Label({
            label: _('Use at least one modifier, for example <Alt>space or <Super>s'),
            css_classes: ['error'],
            wrap: true,
            visible: false,
        });
        box.append(this._error);

        box.append(new Gtk.Label({
            label: _('Esc to cancel · Backspace to clear'),
            css_classes: ['dim-label'],
        }));

        const buttons = new Gtk.Box({
            orientation: Gtk.Orientation.HORIZONTAL,
            spacing: 6,
            halign: Gtk.Align.END,
            margin_top: 6,
        });
        box.append(buttons);

        const cancelButton = new Gtk.Button({label: _('Cancel')});
        cancelButton.connect('clicked', () => this.close());
        buttons.append(cancelButton);

        const saveButton = new Gtk.Button({
            label: _('Save'),
            css_classes: ['suggested-action'],
        });
        saveButton.connect('clicked', () => this._save());
        buttons.append(saveButton);

        this.set_content(box);

        const keyController = new Gtk.EventControllerKey();
        keyController.set_propagation_phase(Gtk.PropagationPhase.CAPTURE);
        keyController.connect('key-pressed',
            (_controller, keyval, _keycode, state) =>
                this._onKeyPressed(keyval, state));
        this.add_controller(keyController);

        this.present();
    }

    _onKeyPressed(keyval, state) {
        const mods = state & Gtk.accelerator_get_default_mod_mask();

        if (keyval === Gdk.KEY_Escape && !mods) {
            this.close();
            return Gdk.EVENT_STOP;
        }

        if (this._entry.has_focus)
            return Gdk.EVENT_PROPAGATE;

        if (keyval === Gdk.KEY_BackSpace && !mods) {
            this._entry.text = '';
            this._updatePreview();
            return Gdk.EVENT_STOP;
        }

        if (MODIFIER_KEYVALS.has(keyval))
            return Gdk.EVENT_STOP;

        if (!mods && !isFunctionKey(keyval)) {
            this._showError();
            return Gdk.EVENT_STOP;
        }

        const accelerator = Gtk.accelerator_name(keyval, mods);
        if (!accelerator || !Gtk.accelerator_valid(keyval, mods)) {
            this._showError();
            return Gdk.EVENT_STOP;
        }

        this._entry.text = accelerator;
        this._updatePreview();
        return Gdk.EVENT_STOP;
    }

    _updatePreview() {
        const accelerator = normalizeAccelerator(this._entry.text);

        if (accelerator === null) {
            this._showError();
            return;
        }

        this._error.visible = false;
        this._preview.accelerator = accelerator;
        this._accelerator = accelerator;
    }

    _showError() {
        this._error.visible = true;
    }

    _save() {
        const accelerator = normalizeAccelerator(this._entry.text);

        if (accelerator === null) {
            this._showError();
            return;
        }

        this._onApply(accelerator);
        this.close();
    }
}

class SearchOnPointerPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();

        const page = new Adw.PreferencesPage();
        const group = new Adw.PreferencesGroup({
            title: _('Search'),
            description: _('The search box opens on the monitor under the mouse pointer.'),
        });
        page.add(group);

        const row = new Adw.ActionRow({
            title: _('Search shortcut'),
            subtitle: this._getSubtitle(settings),
        });

        const label = new Gtk.ShortcutLabel({
            accelerator: this._getAccelerator(settings),
            valign: Gtk.Align.CENTER,
        });

        const changeButton = new Gtk.Button({
            label: _('Change…'),
            valign: Gtk.Align.CENTER,
        });

        row.add_suffix(label);
        row.add_suffix(changeButton);
        row.activatable_widget = changeButton;
        group.add(row);

        const resetRow = new Adw.ActionRow({
            title: _('Restore the default shortcut'),
            subtitle: 'Alt+Space',
        });

        const resetButton = new Gtk.Button({
            label: _('Reset'),
            valign: Gtk.Align.CENTER,
        });

        resetRow.add_suffix(resetButton);
        resetRow.activatable_widget = resetButton;
        group.add(resetRow);

        changeButton.connect('clicked', () => {
            new ShortcutDialog(window, this._getAccelerator(settings), accelerator => {
                settings.set_strv(KEYBINDING, accelerator ? [accelerator] : []);
            });
        });

        resetButton.connect('clicked', () => settings.reset(KEYBINDING));

        const update = () => {
            const accelerator = this._getAccelerator(settings);
            label.accelerator = accelerator;
            row.subtitle = this._getSubtitle(settings);
        };

        settings.connect(`changed::${KEYBINDING}`, update);
        window.connect('close-request', () => {
            settings.disconnect(update);
            return false;
        });

        const aboutGroup = new Adw.PreferencesGroup({title: _('About')});
        const aboutRow = new Adw.ActionRow({
            title: _('Standalone search box'),
            subtitle: _('Search opens as a small popup. The overview, workspaces, and the app grid stay closed.'),
        });
        aboutRow.subtitle_lines = 2;
        aboutGroup.add(aboutRow);

        const providersRow = new Adw.ActionRow({
            title: _('Same search providers as GNOME'),
            subtitle: _('Applications, settings, files, calculator, and other installed search providers are used.'),
        });
        providersRow.subtitle_lines = 2;
        aboutGroup.add(providersRow);
        page.add(aboutGroup);

        window.add(page);
    }

    _getAccelerator(settings) {
        return settings.get_strv(KEYBINDING)[0] ?? '';
    }

    _getSubtitle(settings) {
        return this._getAccelerator(settings)
            ? _('Currently active')
            : _('Disabled');
    }
}

export default SearchOnPointerPreferences;
