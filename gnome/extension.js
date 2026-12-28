import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import Soup from 'gi://Soup?version=3.0';
import St from 'gi://St';
import Clutter from 'gi://Clutter';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

import * as Logic from './logic.js';

const SOUND_FILES = {
    red: 'alert_red.wav',
    yellow: 'alert_yellow.wav',
    clear: 'all_clear.wav',
};

export default class UAAirRaidExtension extends Extension {
    enable() {
        this._settings = this.getSettings();
        this._session = new Soup.Session({timeout: 10});
        this._cancellable = new Gio.Cancellable();
        this._decoder = new TextDecoder('utf-8');

        this._state = {
            level: 'offline',
            loading: true,
            types: [],
            startedAtMs: 0,
            lastUpdateMs: 0,
            lastAllClearMs: 0,
            lastCheckedMs: 0,
            redCount: -1,
            yellowCount: -1,
            regionName: this._settings.get_string('region-name') || 'м. Київ',
            regionOblast: this._settings.get_string('region-oblast') || '',
        };
        this._initialized = false;
        this._lastStableLevel = '';
        this._etag = '';
        this._lastSummaryMs = 0;
        this._activeRegionId = this._settings.get_string('region-id') || '31';
        this._pollSeq = 0;
        this._pollSourceId = 0;
        this._tickSourceId = 0;
        this._settingsIds = [];
        this._allRegions = null;

        this._buildIndicator();
        this._connectSettings();
        this._schedulePoll();
        this._tickSourceId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 30, () => {
            this._updateUi();
            return GLib.SOURCE_CONTINUE;
        });

        this._poll(true);
    }

    disable() {
        if (this._pollSourceId) {
            GLib.source_remove(this._pollSourceId);
            this._pollSourceId = 0;
        }
        if (this._tickSourceId) {
            GLib.source_remove(this._tickSourceId);
            this._tickSourceId = 0;
        }
        for (const id of this._settingsIds)
            this._settings.disconnect(id);
        this._settingsIds = [];

        if (this._cancellable) {
            this._cancellable.cancel();
            this._cancellable = null;
        }
        if (this._session) {
            this._session.abort();
            this._session = null;
        }
        if (this._indicator) {
            this._indicator.destroy();
            this._indicator = null;
        }
        this._allRegions = null;
        this._settings = null;
    }

    _buildIndicator() {
        this._indicator = new PanelMenu.Button(0.0, this.metadata.name, false);

        const box = new St.BoxLayout({
            style_class: 'panel-status-menu-box ua-airraid-box',
            y_align: Clutter.ActorAlign.CENTER,
        });

        this._dot = new St.Widget({
            style_class: 'ua-airraid-dot ua-airraid-dot-offline',
            y_align: Clutter.ActorAlign.CENTER,
        });

        this._durLabel = new St.Label({
            text: '',
            style_class: 'ua-airraid-duration',
            y_align: Clutter.ActorAlign.CENTER,
            visible: false,
        });

        box.add_child(this._dot);
        box.add_child(this._durLabel);
        this._indicator.add_child(box);

        this._titleItem = new PopupMenu.PopupMenuItem('Завантаження…', {reactive: false});
        this._titleItem.label.add_style_class_name('ua-airraid-status-title');
        this._regionItem = new PopupMenu.PopupMenuItem('', {reactive: false});
        this._regionItem.label.add_style_class_name('ua-airraid-status-meta');
        this._threatsItem = new PopupMenu.PopupMenuItem('', {reactive: false});
        this._metaItem = new PopupMenu.PopupMenuItem('', {reactive: false});
        this._metaItem.label.add_style_class_name('ua-airraid-status-meta');
        this._statsItem = new PopupMenu.PopupMenuItem('', {reactive: false});
        this._statsItem.label.add_style_class_name('ua-airraid-status-meta');

        this._indicator.menu.addMenuItem(this._titleItem);
        this._indicator.menu.addMenuItem(this._regionItem);
        this._indicator.menu.addMenuItem(this._threatsItem);
        this._indicator.menu.addMenuItem(this._metaItem);
        this._indicator.menu.addMenuItem(this._statsItem);
        this._indicator.menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());

        const locSubMenu = new PopupMenu.PopupSubMenuMenuItem('Змінити локацію');
        const searchItem = new PopupMenu.PopupBaseMenuItem({reactive: false, can_focus: false});
        const searchEntry = new St.Entry({
            hint_text: 'Пошук області, району, громади…',
            can_focus: true,
            x_expand: true,
        });
        searchItem.add_child(searchEntry);
        locSubMenu.menu.addMenuItem(searchItem);

        const resultsSection = new PopupMenu.PopupMenuSection();
        locSubMenu.menu.addMenuItem(resultsSection);

        const renderResults = query => {
            resultsSection.removeAll();
            const list = this._ensureRegionsLoaded();
            const matches = Logic.filterRegions(list, query, 8);
            for (const item of matches) {
                const row = new PopupMenu.PopupMenuItem(item.label);
                row.connect('activate', () => {
                    if (!this._settings)
                        return;
                    this._settings.set_string('region-name', item.name);
                    this._settings.set_string('region-oblast', item.parentOblast || '');
                    this._settings.set_string('region-id', String(item.id));
                    searchEntry.text = '';
                    locSubMenu.setSubmenuShown(false);
                });
                resultsSection.addMenuItem(row);
            }
        };

        searchEntry.clutter_text.connect('text-changed', () => renderResults(searchEntry.text));
        locSubMenu.menu.connect('open-state-changed', (_menu, isOpen) => {
            if (isOpen)
                renderResults(searchEntry.text);
        });
        this._indicator.menu.addMenuItem(locSubMenu);

        this._indicator.menu.addAction('Оновити зараз', () => this._poll(true));

        const testMenu = new PopupMenu.PopupSubMenuMenuItem('Тест сповіщення');
        testMenu.menu.addAction('Червона тривога', () => this._triggerTest('red'));
        testMenu.menu.addAction('Жовта тривога', () => this._triggerTest('yellow'));
        testMenu.menu.addAction('Відбій тривоги', () => this._triggerTest('clear'));
        this._indicator.menu.addMenuItem(testMenu);

        this._indicator.menu.addAction('Налаштування', () => this.openPreferences());

        Main.panel.addToStatusArea(this.uuid, this._indicator);
        this._updateUi();
    }

    _connectSettings() {
        const s = this._settings;
        this._settingsIds.push(
            s.connect('changed::region-id', () => {
                const rid = s.get_string('region-id') || '31';
                if (rid !== this._activeRegionId) {
                    this._activeRegionId = rid;
                    this._state.regionName = s.get_string('region-name') || `ID ${rid}`;
                    this._state.regionOblast = s.get_string('region-oblast') || '';
                    this._state.loading = true;
                    this._state.types = [];
                    this._state.startedAtMs = 0;
                    this._initialized = false;
                    this._lastStableLevel = '';
                    this._etag = '';
                    this._updateUi();
                    this._poll(true);
                }
            }),
            s.connect('changed::region-name', () => {
                this._state.regionName = s.get_string('region-name') || `ID ${this._activeRegionId}`;
                this._updateUi();
            }),
            s.connect('changed::region-oblast', () => {
                this._state.regionOblast = s.get_string('region-oblast') || '';
                this._updateUi();
            }),
            s.connect('changed::poll-interval', () => this._schedulePoll()),
            s.connect('changed::show-duration', () => this._updateUi())
        );
    }

    _schedulePoll() {
        if (this._pollSourceId) {
            GLib.source_remove(this._pollSourceId);
            this._pollSourceId = 0;
        }
        const sec = Math.max(10, Math.min(60, this._settings.get_int('poll-interval') || 15));
        this._pollSourceId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, sec, () => {
            this._poll(false);
            return GLib.SOURCE_CONTINUE;
        });
    }

    _ensureRegionsLoaded() {
        if (this._allRegions)
            return this._allRegions;
        try {
            const file = this.dir.get_child('regions_snapshot.json');
            const [ok, bytes] = file.load_contents(null);
            if (ok && bytes) {
                const text = this._decoder.decode(bytes);
                this._allRegions = Logic.flattenRegions(JSON.parse(text));
                return this._allRegions;
            }
        } catch (_e) {}
        this._allRegions = [];
        return this._allRegions;
    }

    _defaultSoundPath(key) {
        const file = SOUND_FILES[key] || SOUND_FILES.clear;
        return this.dir.get_child('sounds').get_child(file).get_path();
    }

    _customSoundPath(key) {
        if (!this._settings)
            return '';
        if (key === 'red')
            return this._settings.get_string('sound-red-path');
        if (key === 'yellow')
            return this._settings.get_string('sound-yellow-path');
        return this._settings.get_string('sound-clear-path');
    }

    _playSound(key) {
        const custom = this._customSoundPath(key) || '';
        const fallback = this._defaultSoundPath(key) || '';
        try {
            Gio.Subprocess.new(
                ['sh', '-c', Logic.SOUND_PLAY_SH, '_', custom, fallback],
                Gio.SubprocessFlags.NONE
            );
        } catch (_e) {}
    }

    _triggerTest(kind) {
        const displayName = this._state.regionName || `ID ${this._activeRegionId}`;
        const t = Logic.buildTestNotification(kind, displayName);
        Main.notify(t.title, t.body);
        this._playSound(t.soundKey);
    }

    _updateUi() {
        if (!this._indicator)
            return;
        const st = this._state;
        const now = Date.now();
        const levelClass = ['clear', 'yellow', 'red', 'offline'].includes(st.level)
            ? st.level
            : 'offline';

        this._dot.style_class = `ua-airraid-dot ua-airraid-dot-${levelClass}`;

        const showDur = this._settings?.get_boolean('show-duration') ?? false;
        const durText = (st.level === 'yellow' || st.level === 'red') && st.startedAtMs > 0
            ? Logic.formatDurationUk(now - st.startedAtMs)
            : '';
        if (showDur && durText) {
            this._durLabel.text = durText;
            this._durLabel.visible = true;
        } else {
            this._durLabel.visible = false;
        }

        const displayName = st.regionName || `ID ${this._activeRegionId}`;
        this._titleItem.label.text = Logic.levelLabelUk(st.level, st.loading);
        this._regionItem.label.text = st.regionOblast
            ? `${displayName} · ${st.regionOblast}`
            : displayName;

        if (st.types.length > 0) {
            this._threatsItem.label.text = `Загрози: ${Logic.formatThreatsUk(st.types)}`;
            this._threatsItem.visible = true;
        } else {
            this._threatsItem.visible = false;
        }

        if (durText) {
            this._metaItem.label.text = `Триває: ${durText} (з ${Logic.formatLocalTimeUk(st.startedAtMs, now)})`;
        } else if (st.lastAllClearMs > 0) {
            this._metaItem.label.text = `Останній відбій: ${Logic.formatLocalTimeUk(st.lastAllClearMs, now)}`;
        } else {
            this._metaItem.label.text = `Оновлено: ${Logic.formatLocalTimeUk(st.lastCheckedMs, now)}`;
        }

        if (st.redCount >= 0 || st.yellowCount >= 0) {
            this._statsItem.label.text =
                `Україна: червоних — ${Math.max(0, st.redCount)}, жовтих — ${Math.max(0, st.yellowCount)}`;
            this._statsItem.visible = true;
        } else {
            this._statsItem.visible = false;
        }
    }

    _applyParsed(parsed) {
        const now = Date.now();
        const prevStable = this._lastStableLevel;
        const prevStarted = this._state.startedAtMs;

        this._state.level = parsed.level;
        this._state.loading = false;
        this._state.types = parsed.types || [];
        this._state.startedAtMs = parsed.startedAtMs || 0;
        this._state.lastUpdateMs = parsed.lastUpdateMs || 0;
        this._state.lastCheckedMs = now;
        if (parsed.regionName)
            this._state.regionName = parsed.regionName;

        if (!this._initialized) {
            this._initialized = true;
            this._lastStableLevel = parsed.level;
            if (parsed.level === 'clear')
                this._state.lastAllClearMs = parsed.lastUpdateMs || now;
            this._updateUi();
            return;
        }

        if (parsed.level === 'clear' && prevStable !== 'clear')
            this._state.lastAllClearMs = parsed.lastUpdateMs || now;

        if (prevStable && prevStable !== parsed.level) {
            const durMs = prevStable !== 'clear' && prevStarted > 0 ? now - prevStarted : 0;
            const tr = Logic.classifyTransition(prevStable, parsed.level, this._state.regionName, durMs);
            if (tr.shouldNotify) {
                if (this._settings?.get_boolean('notify-enabled'))
                    Main.notify(tr.title, tr.body);
                if (this._settings?.get_boolean('sound-enabled'))
                    this._playSound(tr.soundKey);
            }
        }
        this._lastStableLevel = parsed.level;
        this._updateUi();
    }

    _poll(forceSummary) {
        if (!this._session || !this._cancellable)
            return;

        const session = this._session;
        const cancellable = this._cancellable;
        const seq = ++this._pollSeq;
        const rid = (this._activeRegionId || '31').trim();
        const url = `${Logic.API_BASE}/alerts/${encodeURIComponent(rid)}`;
        const msg = Soup.Message.new('GET', url);
        if (this._etag)
            msg.request_headers.append('If-None-Match', this._etag);

        session.send_and_read_async(msg, GLib.PRIORITY_DEFAULT, cancellable, (sess, res) => {
            if (session !== this._session || cancellable.is_cancelled() || seq !== this._pollSeq)
                return;
            try {
                const bytes = sess.send_and_read_finish(res);
                const status = msg.get_status();
                const now = Date.now();
                if (status === Soup.Status.NOT_MODIFIED) {
                    this._state.loading = false;
                    this._state.lastCheckedMs = now;
                    this._updateUi();
                    return;
                }
                if (status >= 200 && status < 300 && bytes) {
                    const etag = msg.response_headers.get_one('ETag');
                    if (etag)
                        this._etag = etag;
                    const text = this._decoder.decode(bytes.get_data());
                    const parsed = Logic.parseRegionStatus(JSON.parse(text), this._state.regionName);
                    if (parsed) {
                        this._applyParsed(parsed);
                        return;
                    }
                }
            } catch (_e) {
                if (cancellable.is_cancelled() || session !== this._session || seq !== this._pollSeq)
                    return;
            }
            this._state.loading = false;
            this._state.level = 'offline';
            this._state.lastCheckedMs = Date.now();
            this._updateUi();
        });

        this._pollSummary(forceSummary);
    }

    _pollSummary(force) {
        if (!this._session || !this._cancellable)
            return;
        const now = Date.now();
        if (!force && this._lastSummaryMs > 0 && now - this._lastSummaryMs < 60000)
            return;
        this._lastSummaryMs = now;

        const session = this._session;
        const cancellable = this._cancellable;
        const msg = Soup.Message.new('GET', `${Logic.API_BASE}/alerts`);
        session.send_and_read_async(msg, GLib.PRIORITY_DEFAULT, cancellable, (sess, res) => {
            if (session !== this._session || cancellable.is_cancelled())
                return;
            try {
                const bytes = sess.send_and_read_finish(res);
                if (msg.get_status() >= 200 && msg.get_status() < 300 && bytes) {
                    const text = this._decoder.decode(bytes.get_data());
                    const sum = Logic.parseNationwideSummary(JSON.parse(text));
                    if (sum) {
                        this._state.redCount = sum.redCount;
                        this._state.yellowCount = sum.yellowCount;
                        this._updateUi();
                    }
                }
            } catch (_e) {}
        });
    }
}
