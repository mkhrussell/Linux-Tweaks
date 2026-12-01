// Search on Pointer
//
// Opens a standalone search box on the monitor under the mouse pointer.
// Unlike the overview, this does not show workspaces, the dash or the app
// grid: it is only a search field plus its results, similar to KRunner or
// the COSMIC launcher.
//
// Results come from GNOME's own search providers (applications, settings,
// files, calculator, …) so the extension reuses the same indexes without
// reimplementing them.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Pango from 'gi://Pango';
import Shell from 'gi://Shell';
import St from 'gi://St';

import {Extension, gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as RemoteSearch from 'resource:///org/gnome/shell/ui/remoteSearch.js';
import * as SystemActions from 'resource:///org/gnome/shell/misc/systemActions.js';
import {ensureActorVisibleInScrollView} from 'resource:///org/gnome/shell/misc/animationUtils.js';

const KEYBINDING = 'toggle-search';

const SEARCH_PROVIDERS_SCHEMA = 'org.gnome.desktop.search-providers';

const SEARCH_DELAY_MS = 120;
const RESULT_ICON_SIZE = 24;
const MAX_RESULTS_PER_PROVIDER = 5;
const MAX_RESULTS = 40;

const PANEL_MIN_WIDTH = 320;
const PANEL_MAX_WIDTH = 720;
const PANEL_MAX_TOP_OFFSET = 0.18;
const RESULTS_MAX_HEIGHT = 420;

export default class SearchOnPointerExtension extends Extension {
    enable() {
        this._settings = this.getSettings();

        this._providers = [];
        this._searchSettings = null;
        this._searchGroups = new Map();

        this._rows = [];
        this._currentResults = [];
        this._selectedIndex = -1;
        this._searchTimeoutId = 0;
        this._searchSeq = 0;
        this._cancellable = null;
        this._currentTerms = [];
        this._activateOnResults = false;
        this._resultsMaxHeight = RESULTS_MAX_HEIGHT;

        this._keybindingAdded = false;
        this._keybindingAction = Meta.KeyBindingAction.NONE;

        this._overviewShowingId = 0;
        this._systemModalId = 0;
        this._monitorsChangedId = 0;
        this._stageSizeId = 0;

        this._buildProviders();
        this._buildUI();

        this._settings.connectObject(
            `changed::${KEYBINDING}`, () => this._addKeybinding(), this);

        this._addKeybinding();

        this._overviewShowingId = Main.overview.connect('showing', () => {
            if (this._overlay?.visible)
                this._close();
        });

        this._systemModalId = Main.layoutManager.connect('system-modal-opened', () => {
            if (this._overlay?.visible)
                this._close();
        });

        this._monitorsChangedId = Main.layoutManager.connect('monitors-changed', () => {
            if (this._overlay?.visible)
                this._position();
        });

        this._stageSizeId = global.stage.connect('notify::size', () => {
            if (this._overlay?.visible)
                this._position();
        });
    }

    disable() {
        this._removeKeybinding();

        this._cancelPendingWork();
        this._destroyUI();

        if (this._overviewShowingId) {
            Main.overview.disconnect(this._overviewShowingId);
            this._overviewShowingId = 0;
        }

        if (this._systemModalId) {
            Main.layoutManager.disconnect(this._systemModalId);
            this._systemModalId = 0;
        }

        if (this._monitorsChangedId) {
            Main.layoutManager.disconnect(this._monitorsChangedId);
            this._monitorsChangedId = 0;
        }

        if (this._stageSizeId) {
            global.stage.disconnect(this._stageSizeId);
            this._stageSizeId = 0;
        }

        this._searchSettings?.disconnectObject(this);
        this._searchSettings = null;

        Shell.AppSystem.get_default().disconnectObject(this);

        this._settings?.disconnectObject(this);
        this._settings = null;

        this._providers = [];
        this._searchGroups.clear();
    }

    // ---------------------------------------------------------------------
    // Keybinding
    // ---------------------------------------------------------------------

    _addKeybinding() {
        this._removeKeybinding();

        this._keybindingAction = Main.wm.addKeybinding(
            KEYBINDING,
            this._settings,
            Meta.KeyBindingFlags.IGNORE_AUTOREPEAT,
            Shell.ActionMode.NORMAL | Shell.ActionMode.POPUP,
            this._toggle.bind(this));

        this._keybindingAdded = true;
    }

    _removeKeybinding() {
        if (!this._keybindingAdded)
            return;

        Main.wm.removeKeybinding(KEYBINDING);
        this._keybindingAdded = false;
    }

    _toggle() {
        if (this._overlay?.visible)
            this._close();
        else
            this._open();
    }

    // ---------------------------------------------------------------------
    // Search providers
    // ---------------------------------------------------------------------

    _buildProviders() {
        this._searchSettings = new Gio.Settings({
            schema_id: SEARCH_PROVIDERS_SCHEMA,
        });
        this._searchSettings.connectObject('changed',
            () => this._reloadProviders(), this);

        Shell.AppSystem.get_default().connectObject('installed-changed',
            () => this._reloadProviders(), this);

        this._reloadProviders();
    }

    _reloadProviders() {
        this._providers =
            RemoteSearch.loadRemoteSearchProviders(this._searchSettings);

        if (this._overlay?.visible && this._currentTerms.length > 0)
            this._startSearch(this._currentTerms);
    }

    // ---------------------------------------------------------------------
    // UI
    // ---------------------------------------------------------------------

    _buildUI() {
        this._overlay = new St.Widget({
            style_class: 'search-on-pointer-overlay',
            reactive: true,
            can_focus: false,
            visible: false,
        });
        Main.layoutManager.uiGroup.add_child(this._overlay);

        this._panel = new St.BoxLayout({
            style_class: 'search-on-pointer-panel',
            orientation: Clutter.Orientation.VERTICAL,
            reactive: true,
        });
        this._overlay.add_child(this._panel);

        this._entry = new St.Entry({
            style_class: 'search-entry',
            hint_text: _('Search apps, files, and settings'),
            x_expand: true,
        });
        this._entry.set_primary_icon(new St.Icon({
            style_class: 'search-entry-icon',
            icon_name: 'edit-find-symbolic',
        }));
        this._panel.add_child(this._entry);

        this._resultsBox = new St.BoxLayout({
            style_class: 'list-search-results search-on-pointer-results',
            orientation: Clutter.Orientation.VERTICAL,
            x_expand: true,
        });

        this._resultsScroll = new St.ScrollView({
            style_class: 'search-display vfade',
            overlay_scrollbars: true,
            x_expand: true,
            visible: false,
            child: this._resultsBox,
        });
        this._panel.add_child(this._resultsScroll);

        this._statusLabel = new St.Label({
            style_class: 'search-on-pointer-status',
            x_align: Clutter.ActorAlign.CENTER,
            visible: false,
        });
        this._panel.add_child(this._statusLabel);

        this._keyController = new Clutter.KeyController();
        this._keyController.connect('key-press', () => this._onKeyPress());
        this._entry.add_action_full(
            'search-on-pointer-key', Clutter.EventPhase.CAPTURE,
            this._keyController);

        this._entry.clutter_text.connect('text-changed',
            () => this._onTextChanged());
        this._entry.clutter_text.connect('activate',
            () => this._activateSelected());

        this._overlay.connect('button-press-event',
            (_actor, event) => this._onOverlayButtonPress(event));
        this._overlay.connect('notify::mapped', () => {
            if (this._overlay?.mapped)
                this._focusEntry();
        });
    }

    _destroyUI() {
        if (this._overlay) {
            this._overlay.destroy();
            this._overlay = null;
            this._panel = null;
            this._entry = null;
            this._resultsBox = null;
            this._resultsScroll = null;
            this._statusLabel = null;
            this._keyController = null;
        }
    }

    _open() {
        if (!this._overlay || this._overlay.visible)
            return;

        if (Main.overview.visible)
            Main.overview.hide();

        this._currentTerms = [];
        this._activateOnResults = false;
        this._selectedIndex = -1;

        this._entry.text = '';
        this._clearResults();
        this._showStatus(null);

        this._position();
        this._overlay.show();

        this._focusEntry();
        GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
            if (this._overlay?.visible)
                this._focusEntry();
            return GLib.SOURCE_REMOVE;
        });
    }

    _close() {
        if (!this._overlay || !this._overlay.visible)
            return;

        this._cancelPendingWork();
        this._clearResults();
        this._overlay.hide();
        this._entry.text = '';
    }

    _focusEntry() {
        if (!this._entry)
            return;

        this._entry.grab_key_focus();
        this._entry.clutter_text.set_cursor_visible(true);
        this._entry.clutter_text.set_selection(0, 0);
    }

    _position() {
        const monitor = this._getPointerMonitor();
        if (!monitor)
            return;

        this._overlay.set_size(global.stage.width, global.stage.height);

        const width = Math.min(
            PANEL_MAX_WIDTH,
            Math.max(PANEL_MIN_WIDTH, monitor.width - 96));
        const x = monitor.x + Math.floor((monitor.width - width) / 2);
        const y = monitor.y + Math.max(
            24, Math.round(monitor.height * PANEL_MAX_TOP_OFFSET));

        this._panel.set_width(width);
        this._panel.set_position(x, y);

        this._resultsMaxHeight = Math.min(
            RESULTS_MAX_HEIGHT,
            Math.max(140, monitor.height - (y - monitor.y) - 140));
    }

    _getPointerMonitor() {
        const [x, y] = global.get_pointer();

        return Main.layoutManager.findMonitorForPoint(x, y) ??
            Main.layoutManager.primaryMonitor;
    }

    _onOverlayButtonPress(event) {
        const actor = global.stage.get_event_actor(event);

        if (this._panel?.contains(actor))
            return Clutter.EVENT_PROPAGATE;

        this._close();
        return Clutter.EVENT_STOP;
    }

    _onKeyPress() {
        const [success, keyval] = this._keyController.get_key();

        if (!success)
            return Clutter.EVENT_PROPAGATE;

        if (keyval === Clutter.KEY_Escape) {
            if (this._entry.text)
                this._entry.text = '';
            else
                this._close();
            return Clutter.EVENT_STOP;
        }

        if (keyval === Clutter.KEY_Down) {
            this._selectRelative(1);
            return Clutter.EVENT_STOP;
        }

        if (keyval === Clutter.KEY_Up) {
            this._selectRelative(-1);
            return Clutter.EVENT_STOP;
        }

        return Clutter.EVENT_PROPAGATE;
    }

    // ---------------------------------------------------------------------
    // Search
    // ---------------------------------------------------------------------

    _onTextChanged() {
        if (!this._overlay?.visible)
            return;

        const text = this._entry.text ?? '';
        const terms = text.trim().split(/\s+/).filter(term => term.length > 0);

        this._currentTerms = terms;

        if (terms.length === 0) {
            this._cancelPendingWork();
            this._clearResults();
            this._showStatus(null);
            return;
        }

        this._scheduleSearch();
    }

    _scheduleSearch() {
        if (this._searchTimeoutId > 0)
            GLib.source_remove(this._searchTimeoutId);

        this._searchTimeoutId = GLib.timeout_add_once(
            GLib.PRIORITY_DEFAULT, SEARCH_DELAY_MS, () => {
                this._searchTimeoutId = 0;
                this._startSearch(this._currentTerms);
            });
    }

    async _startSearch(terms, activateOnResults = false) {
        const shouldActivate = activateOnResults || this._activateOnResults;

        this._cancelPendingWork();
        this._activateOnResults = shouldActivate;

        const seq = ++this._searchSeq;
        const cancellable = new Gio.Cancellable();
        this._cancellable = cancellable;

        this._searchGroups.clear();

        // Applications are available synchronously, so show them immediately
        // instead of waiting for the slower remote providers.
        const appGroup = this._searchApplications(terms);
        if (appGroup.metas.length > 0)
            this._searchGroups.set('applications', appGroup);

        this._renderResults(false);

        if (this._providers.length === 0) {
            this._cancellable = null;
            this._renderResults(true);
            return;
        }

        await Promise.all(this._providers.map(async provider => {
            const group = await this._searchProvider(provider, terms, cancellable);

            if (seq !== this._searchSeq || cancellable.is_cancelled())
                return;

            if (group.metas.length > 0)
                this._searchGroups.set(provider.id, group);

            this._renderResults(false);
        }));

        if (seq !== this._searchSeq || cancellable.is_cancelled())
            return;

        this._cancellable = null;
        this._renderResults(true);
    }

    _searchApplications(terms) {
        const appSystem = Shell.AppSystem.get_default();
        const usage = Shell.AppUsage.get_default();
        const systemActions = SystemActions.getDefault();

        const ids = [];
        for (const group of Shell.AppSystem.search(terms.join(' ')))
            ids.push(...group.sort((a, b) => usage.compare(a, b)));

        ids.push(...systemActions.getMatchingActions(terms));

        const seen = new Set();
        const metas = [];

        for (const id of ids) {
            if (metas.length >= MAX_RESULTS_PER_PROVIDER)
                break;

            if (seen.has(id))
                continue;

            seen.add(id);

            if (id.endsWith('.desktop')) {
                const app = appSystem.lookup_app(id);
                if (!app)
                    continue;

                metas.push({
                    id: app.get_id(),
                    name: app.get_name(),
                    createIcon: size => app.create_icon_texture(size),
                });
            } else {
                const iconName = systemActions.getIconName(id);

                metas.push({
                    id,
                    name: systemActions.getName(id),
                    createIcon: size => new St.Icon({
                        icon_name: iconName ?? 'application-x-executable-symbolic',
                        icon_size: size,
                        style_class: 'system-action-icon',
                    }),
                });
            }
        }

        return {provider: {id: 'applications'}, metas};
    }

    async _searchProvider(provider, terms, cancellable) {
        try {
            let ids = await provider.getInitialResultSet(terms, cancellable);

            if (!ids || ids.length === 0 || cancellable.is_cancelled())
                return {provider, metas: []};

            const max = provider.maxResults ?? MAX_RESULTS_PER_PROVIDER;
            ids = provider.filterResults
                ? provider.filterResults(ids, max)
                : ids.slice(0, max);

            if (ids.length === 0)
                return {provider, metas: []};

            const metas = await provider.getResultMetas(ids, cancellable);

            return {provider, metas: metas ?? []};
        } catch (e) {
            if (!cancellable.is_cancelled())
                console.warn(`[${this.uuid}] Search provider "${provider.id}" failed: ${e}`);

            return {provider, metas: []};
        }
    }

    _cancelPendingWork() {
        if (this._searchTimeoutId > 0) {
            GLib.source_remove(this._searchTimeoutId);
            this._searchTimeoutId = 0;
        }

        this._cancellable?.cancel();
        this._cancellable = null;
        this._activateOnResults = false;
        this._searchGroups.clear();
    }

    _renderResults(final) {
        const previousSelection = this._selectedIndex;

        for (const row of this._rows)
            row.destroy();

        this._rows = [];
        this._currentResults = [];
        this._selectedIndex = -1;

        const results = [];
        const addGroup = group => {
            for (const meta of group.metas) {
                if (results.length >= MAX_RESULTS)
                    return;
                if (meta?.name)
                    results.push({provider: group.provider, meta});
            }
        };

        const appGroup = this._searchGroups.get('applications');
        if (appGroup)
            addGroup(appGroup);

        for (const provider of this._providers) {
            const group = this._searchGroups.get(provider.id);
            if (group)
                addGroup(group);
        }

        this._currentResults = results;

        if (results.length === 0) {
            this._resultsScroll.hide();

            if (final) {
                this._activateOnResults = false;
                this._showStatus(_('No results'));
            } else {
                this._showStatus(_('Searching…'));
            }

            return;
        }

        this._showStatus(null);

        for (const [index, result] of results.entries())
            this._rows.push(this._createRow(result, index));

        const estimatedHeight = results.reduce(
            (height, result) => height + (result.meta.description ? 50 : 42), 0);
        this._resultsScroll.set_height(
            Math.min(this._resultsMaxHeight, estimatedHeight + 6));
        this._resultsScroll.show();

        this._select(Math.min(
            Math.max(previousSelection, 0), this._rows.length - 1));

        if (final && this._activateOnResults) {
            this._activateOnResults = false;
            this._activateSelected();
        }
    }

    _createRow(result, index) {
        const row = new St.Button({
            style_class: 'list-search-result search-on-pointer-result',
            reactive: true,
            can_focus: false,
            track_hover: true,
            x_expand: true,
        });

        const content = new St.BoxLayout({
            style_class: 'list-search-result-content',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_expand: true,
            y_align: Clutter.ActorAlign.CENTER,
        });
        content.clip_to_allocation = true;

        const titleBox = new St.BoxLayout({
            style_class: 'list-search-result-title',
            y_align: Clutter.ActorAlign.CENTER,
        });

        let icon = null;
        try {
            icon = result.meta.createIcon?.(RESULT_ICON_SIZE) ?? null;
        } catch (e) {
            console.warn(`[${this.uuid}] Could not create a result icon: ${e}`);
        }

        if (!icon) {
            icon = new St.Icon({
                icon_name: 'application-x-executable-symbolic',
                icon_size: RESULT_ICON_SIZE,
            });
        }

        titleBox.add_child(icon);
        titleBox.add_child(new St.Label({
            text: result.meta.name,
            y_align: Clutter.ActorAlign.CENTER,
        }));

        content.add_child(titleBox);

        if (result.meta.description) {
            const description = (result.meta.description.split('\n')[0] ?? '')
                .slice(0, 160);
            const label = new St.Label({
                text: description,
                style_class: 'list-search-result-description',
                y_align: Clutter.ActorAlign.CENTER,
                x_expand: true,
            });
            label.clutter_text.set_ellipsize(Pango.EllipsizeMode.END);
            label.clutter_text.set_line_wrap(false);
            content.add_child(label);
        }

        row.set_child(content);
        row.connect('clicked', () => this._activateResult(result));
        row.connect('notify::hover', () => {
            if (row.hover)
                this._select(index);
        });

        this._resultsBox.add_child(row);

        return row;
    }

    _clearResults() {
        for (const row of this._rows)
            row.destroy();

        this._rows = [];
        this._currentResults = [];
        this._selectedIndex = -1;
        this._resultsScroll?.hide();
    }

    _showStatus(text) {
        if (!this._statusLabel)
            return;

        if (!text) {
            this._statusLabel.hide();
            return;
        }

        this._statusLabel.text = text;
        this._statusLabel.show();
    }

    // ---------------------------------------------------------------------
    // Selection and activation
    // ---------------------------------------------------------------------

    _select(index) {
        if (this._rows.length === 0)
            return;

        const count = this._rows.length;
        index = ((index % count) + count) % count;

        if (this._selectedIndex >= 0)
            this._rows[this._selectedIndex]?.remove_style_pseudo_class('selected');

        this._selectedIndex = index;

        const row = this._rows[index];
        row.add_style_pseudo_class('selected');
        ensureActorVisibleInScrollView(this._resultsScroll, row);
    }

    _selectRelative(delta) {
        if (this._rows.length === 0)
            return;

        const start = this._selectedIndex >= 0 ? this._selectedIndex : 0;
        this._select(start + delta);
    }

    _activateSelected() {
        if (!this._overlay?.visible)
            return;

        if (this._rows.length === 0) {
            if (this._currentTerms.length === 0)
                return;

            this._startSearch(this._currentTerms, true);
            return;
        }

        const index = this._selectedIndex >= 0 ? this._selectedIndex : 0;
        this._activateResult(this._currentResults[index]);
    }

    _activateResult(result) {
        if (!result)
            return;

        const {provider, meta} = result;
        const terms = this._currentTerms;

        this._close();

        try {
            if (meta.clipboardText)
                St.Clipboard.get_default().set_text(
                    St.ClipboardType.CLIPBOARD, meta.clipboardText);

            if (provider.id === 'applications') {
                if (meta.id.endsWith('.desktop')) {
                    Shell.AppSystem.get_default().lookup_app(meta.id)?.activate();
                } else {
                    SystemActions.getDefault().activateAction(meta.id);
                }
            } else {
                provider.activateResult(meta.id, terms);
            }
        } catch (e) {
            console.warn(`[${this.uuid}] Could not activate "${meta.name}": ${e}`);
        }
    }
}
